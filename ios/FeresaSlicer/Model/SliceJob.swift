// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

@MainActor
final class SliceJob: ObservableObject {
    @Published private(set) var catalog: [String:[String]] = [:]
    @Published private(set) var part: Part?
    @Published private(set) var preparing = false
    @Published private(set) var loading = false
    @Published private(set) var slicing = false
    @Published private(set) var progress = 0
    @Published private(set) var stage = ""
    @Published private(set) var result: Toolpath?
    @Published private(set) var modelError: String?
    @Published var failure: String?
    @Published var settings = Settings() {
        didSet {
            if settings != oldValue { result = nil }
        }
    }
    private var selection: UUID?
    private let engine = Slicing.shared
    private let defaults = UserDefaults.standard
    var ready: Bool {
        !loading && !slicing && !preparing && part != nil && !settings.printer.isEmpty
            && !settings.process.isEmpty && !settings.filament.isEmpty
    }

    func start() async {
        guard catalog.isEmpty, !loading else { return }
        let printer = defaults.string(forKey: "orca.printer") ?? ""
        await selectPrinter(printer)
        if catalog.isEmpty && !printer.isEmpty { await selectPrinter("") }
        if let filament = defaults.string(forKey: "orca.filament"), catalog["filaments"]?.contains(filament) == true {
            settings.filament = filament
        }
        if let process = defaults.string(forKey: "orca.process"), catalog["processes"]?.contains(process) == true {
            settings.process = process
        }
    }

    func selectPrinter(_ printer: String) async {
        guard !loading, !slicing else { return }
        loading = true
        defer { loading = false }
        do {
            let profiles = try await engine.catalog(printer)
            catalog = profiles
            if printer != settings.printer {
                settings = Settings(printer: printer)
                defaults.set(printer, forKey: "orca.printer")
                if let bed = profiles["bed"], bed.count == 2,
                   let w = Double(bed[0]), let d = Double(bed[1]), w > 0, d > 0 {
                    defaults.set(w, forKey: "printer.bedWidth")
                    defaults.set(d, forKey: "printer.bedDepth")
                }
            }
        } catch { failure = error.localizedDescription }
    }
    func choose(_ kind: ProfileKind, _ name: String) async {
        guard !slicing && !loading else { return }
        switch kind {
        case .printer:
            if name != settings.printer {
                await selectPrinter(name)
                if name == settings.printer {
                    defaults.removeObject(forKey: "orca.filament")
                    defaults.removeObject(forKey: "orca.process")
                }
            }
        case .filament:
            settings.filament = name
            defaults.set(name, forKey: "orca.filament")
        case .process:
            settings = Settings(printer: settings.printer, filament: settings.filament, process: name)
            defaults.set(name, forKey: "orca.process")
        }
    }

    func prepare(_ model: ImportedModel?) async {
        selection = model?.id
        result = nil
        modelError = nil
        preparing = false
        if let old = part { try? FileManager.default.removeItem(at: old.mesh) }
        part = nil
        guard let model, model.format != .gcode else { return }
        preparing = true
        defer { if selection == model.id { preparing = false } }
        do {
            let loaded = try await engine.load(model.localURL, name: model.displayName)
            guard selection == model.id, !Task.isCancelled else {
                try? FileManager.default.removeItem(at: loaded.mesh)
                return
            }
            part = loaded
        } catch {
            if selection == model.id { modelError = error.localizedDescription }
        }
    }

    func preview(for model: ImportedModel?) -> ImportedModel? {
        guard let model, selection == model.id, let part else { return nil }
        return ImportedModel(id: model.id, displayName: model.displayName, storedFilename: part.mesh.lastPathComponent,
                             localURL: part.mesh, format: .stl)
    }

    func slice() async {
        guard ready, let part else { return }
        slicing = true
        result = nil
        progress = 0
        stage = String(localized: "Slicing…")
        defer { slicing = false }
        do {
            let output = try await engine.slice(part, settings: settings) { [weak self] percent, message in
                Task { @MainActor in
                    guard let self, self.slicing else { return }
                    self.progress = min(100, max(0,percent))
                    self.stage = message
                }
            }
            if self.part?.id == part.id { result = output }
        } catch { failure = error.localizedDescription }
    }
}
