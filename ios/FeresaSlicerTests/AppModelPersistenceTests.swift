// SPDX-License-Identifier: AGPL-3.0-only
import XCTest
@testable import FeresaSlicer

@MainActor
final class AppModelPersistenceTests: XCTestCase {
    func testManifestStoresVersionAndRelativeFilenameOnly() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let source = try fixture.source(named: "part.STL")

        let model = AppModel(applicationSupportDirectory: fixture.appSupport)
        await model.importDocuments(from: [source])

        let data = try Data(contentsOf: fixture.manifestURL)
        let manifest = try JSONDecoder().decode(ModelLibraryManifest.self, from: data)
        let entry = try XCTUnwrap(manifest.models.first)
        XCTAssertEqual(manifest.version, ModelLibraryManifest.currentVersion)
        XCTAssertEqual(entry.displayName, "part.STL")
        XCTAssertFalse(entry.storedFilename.contains("/"))
        XCTAssertFalse(entry.storedFilename.contains("\\"))
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains(fixture.root.path))
        XCTAssertEqual(model.models.first?.storedFilename, entry.storedFilename)
    }

    func testRelativeManifestSurvivesSandboxRootRelocation() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let source = try fixture.source(named: "relocatable.stl")

        let firstLaunch = AppModel(applicationSupportDirectory: fixture.appSupport)
        await firstLaunch.importDocuments(from: [source])
        let modelID = try XCTUnwrap(firstLaunch.models.first?.id)

        let relocatedSupport = fixture.root.appendingPathComponent(
            "RelocatedApplicationSupport",
            isDirectory: true
        )
        try FileManager.default.createDirectory(
            at: relocatedSupport,
            withIntermediateDirectories: true
        )
        try FileManager.default.moveItem(
            at: fixture.libraryRoot,
            to: relocatedSupport.appendingPathComponent("FeresaSlicer", isDirectory: true)
        )

        let secondLaunch = AppModel(applicationSupportDirectory: relocatedSupport)
        let restored = try XCTUnwrap(secondLaunch.models.first)
        XCTAssertEqual(restored.id, modelID)
        XCTAssertTrue(restored.localURL.path.hasPrefix(relocatedSupport.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: restored.localURL.path))
    }

    func testStartupReconcilesMissingRecordsAndOrphanedFiles() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let firstSource = try fixture.source(named: "first.stl")
        let secondSource = try fixture.source(named: "second.obj")

        let firstLaunch = AppModel(applicationSupportDirectory: fixture.appSupport)
        await firstLaunch.importDocuments(from: [firstSource, secondSource])
        XCTAssertEqual(firstLaunch.models.count, 2)

        let missingModel = try XCTUnwrap(
            firstLaunch.models.first { $0.displayName == "first.stl" }
        )
        try FileManager.default.removeItem(at: missingModel.localURL)
        let orphan = fixture.modelsDirectory.appendingPathComponent("orphan.stl")
        try Data("orphan".utf8).write(to: orphan)

        let secondLaunch = AppModel(applicationSupportDirectory: fixture.appSupport)
        XCTAssertEqual(secondLaunch.models.map(\.displayName), ["second.obj"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan.path))

        let manifestData = try Data(contentsOf: fixture.manifestURL)
        let manifest = try JSONDecoder().decode(ModelLibraryManifest.self, from: manifestData)
        XCTAssertEqual(manifest.models.map(\.displayName), ["second.obj"])
    }

    func testFailedManifestCommitRollsBackCopiedFileAndPublishedState() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let source = try fixture.source(named: "rollback.stl")
        try FileManager.default.createDirectory(
            at: fixture.manifestURL,
            withIntermediateDirectories: true
        )

        let model = AppModel(applicationSupportDirectory: fixture.appSupport)
        await model.importDocuments(from: [source])

        XCTAssertTrue(model.models.isEmpty)
        XCTAssertNotNil(model.importErrorMessage)
        XCTAssertFalse(model.isImporting)
        let copiedFiles = try FileManager.default.contentsOfDirectory(
            at: fixture.modelsDirectory,
            includingPropertiesForKeys: nil
        )
        XCTAssertTrue(copiedFiles.isEmpty)
    }

    func testFailedBatchRollsBackOnlyNewFilesAndPreservesPreviousCommit() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let committedSource = try fixture.source(named: "committed.stl")
        let stagedSource = try fixture.source(named: "staged.obj")
        let unsupportedSource = try fixture.source(named: "unsupported.txt")
        let model = AppModel(applicationSupportDirectory: fixture.appSupport)

        await model.importDocuments(from: [committedSource])
        let committedModel = try XCTUnwrap(model.models.first)
        await model.importDocuments(from: [stagedSource, unsupportedSource])

        XCTAssertEqual(model.models.map(\.displayName), ["committed.stl"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: committedModel.localURL.path))
        XCTAssertNotNil(model.importErrorMessage)
        let copiedFiles = try FileManager.default.contentsOfDirectory(
            at: fixture.modelsDirectory,
            includingPropertiesForKeys: nil
        )
        XCTAssertEqual(copiedFiles.map(\.lastPathComponent), [committedModel.storedFilename])

        let manifestData = try Data(contentsOf: fixture.manifestURL)
        let manifest = try JSONDecoder().decode(ModelLibraryManifest.self, from: manifestData)
        XCTAssertEqual(manifest.models.map(\.displayName), ["committed.stl"])
    }

    func testConcurrentOpenRequestsAreSerializedWithoutDroppingFiles() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let firstSource = try fixture.source(named: "first.stl", byteCount: 1_000_000)
        let secondSource = try fixture.source(named: "second.3mf", byteCount: 1_000_000)
        let model = AppModel(applicationSupportDirectory: fixture.appSupport)

        let firstImport = Task { @MainActor in
            await model.importDocuments(from: [firstSource])
        }
        let secondImport = Task { @MainActor in
            await model.importDocuments(from: [secondSource])
        }
        await firstImport.value
        await secondImport.value

        XCTAssertEqual(Set(model.models.map(\.displayName)), ["first.stl", "second.3mf"])
        XCTAssertEqual(model.models.count, 2)
        XCTAssertFalse(model.isImporting)

        let manifestData = try Data(contentsOf: fixture.manifestURL)
        let manifest = try JSONDecoder().decode(ModelLibraryManifest.self, from: manifestData)
        XCTAssertEqual(manifest.models.count, 2)
    }

    func testLegacyAbsoluteURLManifestMigratesToCurrentRelativeSchema() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try FileManager.default.createDirectory(
            at: fixture.modelsDirectory,
            withIntermediateDirectories: true
        )
        let storedFilename = "legacy-part.stl"
        let storedFile = fixture.modelsDirectory.appendingPathComponent(storedFilename)
        try Data("solid legacy\nendsolid legacy\n".utf8).write(to: storedFile)
        let legacyRecord = LegacyImportedModelRecord(
            id: UUID(),
            displayName: "legacy part.stl",
            localURL: URL(fileURLWithPath: "/old/sandbox/ImportedModels/\(storedFilename)"),
            format: .stl
        )
        try JSONEncoder().encode([legacyRecord]).write(to: fixture.manifestURL)

        let model = AppModel(applicationSupportDirectory: fixture.appSupport)

        XCTAssertEqual(model.models.map(\.displayName), ["legacy part.stl"])
        XCTAssertEqual(model.models.first?.localURL, storedFile)
        let migratedData = try Data(contentsOf: fixture.manifestURL)
        let migrated = try JSONDecoder().decode(ModelLibraryManifest.self, from: migratedData)
        XCTAssertEqual(migrated.version, ModelLibraryManifest.currentVersion)
        XCTAssertEqual(migrated.models.first?.storedFilename, storedFilename)
        XCTAssertFalse(String(decoding: migratedData, as: UTF8.self).contains("/old/sandbox"))
    }

    func testCorruptManifestKeepsImportedFilesAndReportsRecoveryWarning() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try FileManager.default.createDirectory(
            at: fixture.modelsDirectory,
            withIntermediateDirectories: true
        )
        let existingFile = fixture.modelsDirectory.appendingPathComponent("kept-part.stl")
        try Data("solid kept\nendsolid kept\n".utf8).write(to: existingFile)
        try Data("not-json".utf8).write(to: fixture.manifestURL)

        let model = AppModel(applicationSupportDirectory: fixture.appSupport)

        XCTAssertTrue(model.models.isEmpty)
        XCTAssertNotNil(model.importErrorMessage)
        XCTAssertTrue(FileManager.default.fileExists(atPath: existingFile.path))
    }
}

private struct Fixture {
    let root: URL
    let incoming: URL
    let appSupport: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        incoming = root.appendingPathComponent("Incoming", isDirectory: true)
        appSupport = root.appendingPathComponent("ApplicationSupport", isDirectory: true)
        try FileManager.default.createDirectory(at: incoming, withIntermediateDirectories: true)
    }

    var libraryRoot: URL {
        appSupport.appendingPathComponent("FeresaSlicer", isDirectory: true)
    }

    var modelsDirectory: URL {
        libraryRoot.appendingPathComponent("ImportedModels", isDirectory: true)
    }

    var manifestURL: URL {
        libraryRoot.appendingPathComponent("model-library.json", isDirectory: false)
    }

    func source(named name: String, byteCount: Int = 32) throws -> URL {
        let url = incoming.appendingPathComponent(name, isDirectory: false)
        try Data(repeating: 0x41, count: byteCount).write(to: url)
        return url
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
