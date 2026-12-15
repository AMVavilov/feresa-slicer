// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var models: [ImportedModel] = []
    @Published var selectedModelID: ImportedModel.ID?
    @Published var selectedDestination: AppDestination = .model
    @Published var importErrorMessage: String?
    @Published private(set) var isImporting = false

    private let fileManager: FileManager
    private let applicationSupportDirectoryOverride: URL?
    private var pendingImports: [PendingImport] = []
    private var isImportWorkerRunning = false

    init(
        fileManager: FileManager = .default,
        applicationSupportDirectory: URL? = nil
    ) {
        self.fileManager = fileManager
        applicationSupportDirectoryOverride = applicationSupportDirectory
        let restoration = restorePersistedModels()
        models = restoration.models
        importErrorMessage = restoration.warning
        selectedModelID = models.first?.id
    }

    var selectedModel: ImportedModel? {
        guard let selectedModelID else { return models.first }
        return models.first { $0.id == selectedModelID }
    }

    /// Enqueues every import request and resumes the caller after its complete batch has
    /// either committed or rolled back. Simultaneous document-open events are therefore
    /// not silently discarded while another file is copying.
    func importDocuments(from urls: [URL]) async {
        guard !urls.isEmpty else { return }

        await withCheckedContinuation { continuation in
            pendingImports.append(PendingImport(urls: urls, continuation: continuation))
            guard !isImportWorkerRunning else { return }

            isImportWorkerRunning = true
            isImporting = true
            Task { await drainImportQueue() }
        }
    }

    private func drainImportQueue() async {
        while !pendingImports.isEmpty {
            let request = pendingImports.removeFirst()
            do {
                try await importBatch(request.urls)
            } catch {
                importErrorMessage = error.localizedDescription
            }
            request.continuation.resume()
        }

        isImporting = false
        isImportWorkerRunning = false
    }

    /// Copies the whole request first and publishes one atomic manifest update only after
    /// every file succeeded. Any copy or manifest failure removes all files staged by this
    /// request and leaves the in-memory library and previous manifest unchanged.
    private func importBatch(_ sourceURLs: [URL]) async throws {
        var importedModels: [ImportedModel] = []

        do {
            for sourceURL in sourceURLs {
                importedModels.append(try await persistImportedDocument(sourceURL))
            }

            let committedModels = models + importedModels
            try persistModelLibrary(committedModels)
            models = committedModels

            if let lastImportedModel = importedModels.last {
                selectedModelID = lastImportedModel.id
                selectedDestination = .model
            }
        } catch {
            rollback(importedModels)
            throw error
        }
    }

    private func persistImportedDocument(_ sourceURL: URL) async throws -> ImportedModel {
        guard let format = SupportedModelFormat(fileURL: sourceURL) else {
            throw ModelImportError.unsupportedExtension(sourceURL.pathExtension)
        }

        let didStartAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let importDirectory = try modelsDirectoryURL()
        try fileManager.createDirectory(at: importDirectory, withIntermediateDirectories: true)

        let modelID = UUID()
        let storedFilename = "\(modelID.uuidString.lowercased()).\(format.rawValue)"
        let destination = importDirectory.appendingPathComponent(storedFilename, isDirectory: false)

        do {
            try await Task.detached(priority: .userInitiated) {
                let workerFileManager = FileManager()
                try workerFileManager.createDirectory(
                    at: importDirectory,
                    withIntermediateDirectories: true
                )
                try workerFileManager.copyItem(at: sourceURL, to: destination)
            }.value
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }

        return ImportedModel(
            id: modelID,
            displayName: sourceURL.lastPathComponent,
            storedFilename: storedFilename,
            localURL: destination,
            format: format
        )
    }

    private func rollback(_ importedModels: [ImportedModel]) {
        for model in importedModels {
            try? fileManager.removeItem(at: model.localURL)
        }
    }

    private func restorePersistedModels() -> RestorationResult {
        do {
            let manifestURL = try modelLibraryManifestURL()
            guard fileManager.fileExists(atPath: manifestURL.path) else {
                _ = try? reconcileOrphanedFiles(referencedFilenames: [])
                return RestorationResult(models: [], warning: nil)
            }

            let data = try Data(contentsOf: manifestURL)
            let decoded = try decodeManifest(data)
            guard decoded.version == ModelLibraryManifest.currentVersion else {
                throw ModelLibraryRestoreError.unsupportedVersion(decoded.version)
            }

            let importDirectory = try modelsDirectoryURL()
            var restoredModels: [ImportedModel] = []
            var referencedFilenames = Set<String>()
            var requiresManifestRewrite = decoded.wasMigrated

            for entry in decoded.models {
                guard Self.isSafeStoredFilename(entry.storedFilename),
                      referencedFilenames.insert(entry.storedFilename).inserted else {
                    requiresManifestRewrite = true
                    continue
                }

                let localURL = importDirectory.appendingPathComponent(
                    entry.storedFilename,
                    isDirectory: false
                )
                var isDirectory: ObjCBool = false
                guard fileManager.fileExists(atPath: localURL.path, isDirectory: &isDirectory),
                      !isDirectory.boolValue else {
                    referencedFilenames.remove(entry.storedFilename)
                    requiresManifestRewrite = true
                    continue
                }

                restoredModels.append(
                    ImportedModel(
                        id: entry.id,
                        displayName: entry.displayName,
                        storedFilename: entry.storedFilename,
                        localURL: localURL,
                        format: entry.format
                    )
                )
            }

            let removedOrphans = (try? reconcileOrphanedFiles(
                referencedFilenames: referencedFilenames
            )) ?? false
            if requiresManifestRewrite || removedOrphans {
                try? persistModelLibrary(restoredModels)
            }
            return RestorationResult(models: restoredModels, warning: nil)
        } catch {
            return RestorationResult(
                models: [],
                warning: String(
                    localized: "The model library could not be restored. Imported files were kept on this device."
                )
            )
        }
    }

    private func decodeManifest(_ data: Data) throws -> DecodedManifest {
        let decoder = JSONDecoder()
        if let manifest = try? decoder.decode(ModelLibraryManifest.self, from: data) {
            return DecodedManifest(
                version: manifest.version,
                models: manifest.models,
                wasMigrated: false
            )
        }

        let legacyModels = try decoder.decode([LegacyImportedModelRecord].self, from: data)
        return DecodedManifest(
            version: ModelLibraryManifest.currentVersion,
            models: legacyModels.map {
                PersistedImportedModel(
                    id: $0.id,
                    displayName: $0.displayName,
                    storedFilename: $0.localURL.lastPathComponent,
                    format: $0.format
                )
            },
            wasMigrated: true
        )
    }

    @discardableResult
    private func reconcileOrphanedFiles(
        referencedFilenames: Set<String>
    ) throws -> Bool {
        let directory = try modelsDirectoryURL()
        guard fileManager.fileExists(atPath: directory.path) else { return false }

        let contents = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsSubdirectoryDescendants]
        )
        var removedAnyFile = false
        for url in contents where !referencedFilenames.contains(url.lastPathComponent) {
            try fileManager.removeItem(at: url)
            removedAnyFile = true
        }
        return removedAnyFile
    }

    private func persistModelLibrary(_ models: [ImportedModel]) throws {
        let manifestURL = try modelLibraryManifestURL()
        try fileManager.createDirectory(
            at: manifestURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let manifest = ModelLibraryManifest(
            models: models.map {
                PersistedImportedModel(
                    id: $0.id,
                    displayName: $0.displayName,
                    storedFilename: $0.storedFilename,
                    format: $0.format
                )
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: manifestURL, options: .atomic)
    }

    private func modelsDirectoryURL() throws -> URL {
        try applicationSupportRootURL()
            .appendingPathComponent("ImportedModels", isDirectory: true)
    }

    private func modelLibraryManifestURL() throws -> URL {
        try applicationSupportRootURL()
            .appendingPathComponent("model-library.json", isDirectory: false)
    }

    private func applicationSupportRootURL() throws -> URL {
        let appSupport = if let applicationSupportDirectoryOverride {
            applicationSupportDirectoryOverride
        } else {
            try fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
        }
        return appSupport.appendingPathComponent("FeresaSlicer", isDirectory: true)
    }

    private static func isSafeStoredFilename(_ filename: String) -> Bool {
        !filename.isEmpty
            && filename != "."
            && filename != ".."
            && URL(fileURLWithPath: filename).lastPathComponent == filename
            && !filename.contains("/")
            && !filename.contains("\\")
    }
}

private extension AppModel {
    struct PendingImport {
        let urls: [URL]
        let continuation: CheckedContinuation<Void, Never>
    }

    struct DecodedManifest {
        let version: Int
        let models: [PersistedImportedModel]
        let wasMigrated: Bool
    }

    struct RestorationResult {
        let models: [ImportedModel]
        let warning: String?
    }
}

private enum ModelLibraryRestoreError: Error {
    case unsupportedVersion(Int)
}

enum ModelImportError: LocalizedError, Equatable {
    case unsupportedExtension(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedExtension(let fileExtension):
            String(
                localized: "Unsupported model format: .\(fileExtension.isEmpty ? "?" : fileExtension)"
            )
        }
    }
}
