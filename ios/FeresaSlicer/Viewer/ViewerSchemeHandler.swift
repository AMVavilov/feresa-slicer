// SPDX-License-Identifier: AGPL-3.0-only
import Foundation
import UniformTypeIdentifiers
import WebKit

final class ViewerSchemeHandler: NSObject, WKURLSchemeHandler {
    private let lock = NSLock()
    private var currentModelURL: URL?
    private let viewerDirectory: URL

    init(viewerDirectory: URL) {
        self.viewerDirectory = viewerDirectory
        super.init()
    }

    convenience init?(bundle: Bundle = .main) {
        guard let directory = bundle.url(forResource: "viewer", withExtension: nil) else {
            return nil
        }
        self.init(viewerDirectory: directory)
    }

    func setCurrentModelURL(_ url: URL?) {
        lock.withLock { currentModelURL = url }
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let requestURL = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(ViewerSchemeError.invalidURL)
            return
        }

        do {
            let resourceURL = try resolve(requestURL)
            let data = try Data(contentsOf: resourceURL, options: .mappedIfSafe)
            let contentType = mimeType(for: resourceURL)
            guard let response = HTTPURLResponse(
                url: requestURL,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: [
                    "Content-Type": contentType,
                    "Content-Length": String(data.count),
                    "Cache-Control": "no-store",
                ]
            ) else {
                throw ViewerSchemeError.invalidResponse
            }
            urlSchemeTask.didReceive(response)
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
        } catch {
            urlSchemeTask.didFailWithError(error)
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}

    private func resolve(_ requestURL: URL) throws -> URL {
        guard requestURL.scheme == "feresa", requestURL.host == "app" else {
            throw ViewerSchemeError.invalidOrigin
        }
        let path = requestURL.path
        switch path {
        case "/viewer/index.html":
            return viewerDirectory.appendingPathComponent("index.html")
        case "/viewer/viewer.bundle.js":
            return viewerDirectory.appendingPathComponent("viewer.bundle.js")
        case "/model/current.stl":
            guard let modelURL = lock.withLock({ currentModelURL }) else {
                throw ViewerSchemeError.noModel
            }
            return modelURL
        default:
            throw ViewerSchemeError.unknownResource(path)
        }
    }

    private func mimeType(for url: URL) -> String {
        if url.pathExtension.lowercased() == "stl" { return "model/stl" }
        return UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
            ?? "application/octet-stream"
    }
}

enum ViewerSchemeError: LocalizedError {
    case invalidURL
    case invalidOrigin
    case invalidResponse
    case noModel
    case unknownResource(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid viewer URL"
        case .invalidOrigin: "Invalid viewer origin"
        case .invalidResponse: "Cannot create a viewer response"
        case .noModel: "No model is available to the viewer"
        case .unknownResource(let path): "Unknown viewer resource: \(path)"
        }
    }
}
