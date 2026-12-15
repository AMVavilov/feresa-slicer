// SPDX-License-Identifier: AGPL-3.0-only
import Foundation
import UniformTypeIdentifiers

enum SupportedModelFormat: String, CaseIterable, Codable, Sendable {
    case stl
    case obj
    case threeMF = "3mf"
    case gcode

    init?(fileURL: URL) {
        self.init(rawValue: fileURL.pathExtension.lowercased())
    }

    var contentType: UTType {
        switch self {
        case .stl:
            UTType(importedAs: "tech.g24.feresaslicer.stl", conformingTo: .data)
        case .obj:
            UTType(importedAs: "tech.g24.feresaslicer.obj", conformingTo: .data)
        case .threeMF:
            UTType(importedAs: "tech.g24.feresaslicer.3mf", conformingTo: .zip)
        case .gcode:
            UTType(importedAs: "tech.g24.feresaslicer.gcode", conformingTo: .plainText)
        }
    }

    static var documentPickerTypes: [UTType] {
        allCases.map(\.contentType)
    }

    var supportsDirectViewerLoading: Bool { self == .stl }
}

struct ImportedModel: Identifiable, Equatable, Sendable {
    let id: UUID
    let displayName: String
    let storedFilename: String
    let localURL: URL
    let format: SupportedModelFormat

    init(
        id: UUID,
        displayName: String,
        storedFilename: String,
        localURL: URL,
        format: SupportedModelFormat
    ) {
        self.id = id
        self.displayName = displayName
        self.storedFilename = storedFilename
        self.localURL = localURL
        self.format = format
    }
}
