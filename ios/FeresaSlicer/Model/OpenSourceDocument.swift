// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

enum OpenSourceDocument: String, CaseIterable, Identifiable {
    case notices
    case license

    var id: Self { self }

    var title: String {
        switch self {
        case .notices:
            String(localized: "Notices")
        case .license:
            String(localized: "AGPL-3.0 license")
        }
    }

    private var resource: (name: String, fileExtension: String?) {
        switch self {
        case .notices:
            ("NOTICE", "md")
        case .license:
            ("Feresa-AGPL-3.0", "txt")
        }
    }

    func text(in bundle: Bundle = .main) throws -> String {
        let resource = resource
        guard let url = bundle.url(
            forResource: resource.name,
            withExtension: resource.fileExtension
        ) else {
            throw OpenSourceDocumentError.missingResource(resource.name)
        }
        return try String(contentsOf: url, encoding: .utf8)
    }
}

enum OpenSourceDocumentError: LocalizedError {
    case missingResource(String)

    var errorDescription: String? {
        switch self {
        case let .missingResource(name):
            String(localized: "The bundled open-source document \(name) is unavailable.")
        }
    }
}
