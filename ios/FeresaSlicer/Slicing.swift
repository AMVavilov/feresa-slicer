// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

struct Part: Identifiable {
    let id = UUID()
    let name: String
    let mesh: URL
}
struct Settings: Equatable {
    var printer = ""
    var filament = ""
    var process = ""
    var infill = -1
    var supports = -1
    var walls = 0
    var height = 0
    var options: [String:String] {
        var result = [String:String]()
        if infill >= 0 { result["sparse_infill_density"] = "\(infill)%" }
        if supports >= 0 { result["enable_support"] = String(supports) }
        if walls > 0 { result["wall_loops"] = String(walls) }
        if height > 0 { result["layer_height"] = String(Double(height) / 100) }
        return result
    }
}
struct Toolpath {
    let url: URL
    let layers: Int
    let seconds: Double
    let grams: Double
    let warnings: [String]
}
enum JobError: LocalizedError {
    case invalidFile, invalidOutput, missingResources
    var errorDescription: String? {
        switch self {
        case .invalidFile: return String(localized: "Select an STL, OBJ or 3MF file up to 64 MB.")
        case .invalidOutput: return String(localized: "No printable layers. Check the model and profile.")
        case .missingResources: return String(localized: "The printer profiles could not be loaded.")
        }
    }
}

actor Slicing {
    static let shared = Slicing()
    private var instance: FeresaEngine?
    private let files = FileManager.default
    private func engine() throws -> FeresaEngine {
        if let instance { return instance }
        guard let resources = Bundle.main.url(forResource: "EngineResources", withExtension: nil)
        else { throw JobError.missingResources }
        let data = URL.cachesDirectory.appending(path: "Orca-35", directoryHint: .isDirectory)
        try files.createDirectory(at: data, withIntermediateDirectories: true)
        let created = try FeresaEngine(resources: resources, data: data)
        instance = created
        return created
    }
    func catalog(_ printer: String) throws -> [String:[String]] {
        try engine().catalog(printer: printer)
    }
    func load(_ url: URL, name: String? = nil) throws -> Part {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard ["stl","obj","3mf"].contains(ext), values.isRegularFile == true,
              let bytes = values.fileSize, (1...64_000_000).contains(bytes) else { throw JobError.invalidFile }
        let base = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let copy = base.appendingPathExtension(ext)
        let mesh = files.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".stl")
        defer { try? files.removeItem(at: copy) }
        try files.copyItem(at: url, to: copy)
        try engine().convert(model: copy, to: mesh)
        return Part(name: name ?? url.lastPathComponent, mesh: mesh)
    }
    func slice(_ part: Part, settings: Settings,
               progress: @escaping @Sendable (Int,String) -> Void) throws -> Toolpath {
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let output = folder.appendingPathComponent((part.name as NSString).deletingPathExtension + ".gcode")
        let stats = try engine().slice(models: [part.mesh], printer: settings.printer,
            filament: settings.filament, process: settings.process, options: settings.options,
            output: output, progress: progress)
        guard let layers = stats["layers"] as? Int, layers > 0,
              let grams = stats["grams"] as? Double, grams > 0,
              let seconds = stats["seconds"] as? Double, seconds > 0,
              (try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) > 0
        else { throw JobError.invalidOutput }
        return Toolpath(url: output, layers: layers, seconds: seconds, grams: grams,
                        warnings: stats["warnings"] as? [String] ?? [])
    }
}
