// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

struct ModelLibraryManifest: Codable, Equatable, Sendable {
    static let currentVersion = 1

    let version: Int
    let models: [PersistedImportedModel]

    init(
        version: Int = ModelLibraryManifest.currentVersion,
        models: [PersistedImportedModel]
    ) {
        self.version = version
        self.models = models
    }
}

struct PersistedImportedModel: Codable, Equatable, Sendable {
    let id: UUID
    let displayName: String
    let storedFilename: String
    let format: SupportedModelFormat
}

struct LegacyImportedModelRecord: Codable, Equatable, Sendable {
    let id: UUID
    let displayName: String
    let localURL: URL
    let format: SupportedModelFormat
}
