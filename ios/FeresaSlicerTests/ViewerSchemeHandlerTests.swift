// SPDX-License-Identifier: AGPL-3.0-only
import WebKit
import XCTest
@testable import FeresaSlicer

@MainActor
final class ViewerSchemeHandlerTests: XCTestCase {
    func testCustomSchemeUsesSuccessfulHTTPResponseForFetch() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let viewerDirectory = root.appendingPathComponent("viewer", isDirectory: true)
        try FileManager.default.createDirectory(at: viewerDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let index = viewerDirectory.appendingPathComponent("index.html")
        try Data("<html></html>".utf8).write(to: index)
        let model = root.appendingPathComponent("part.stl")
        let modelData = Data("solid test\nendsolid test\n".utf8)
        try modelData.write(to: model)

        let handler = ViewerSchemeHandler(viewerDirectory: viewerDirectory)
        handler.setCurrentModelURL(model)
        let task = RecordingSchemeTask(
            request: URLRequest(url: URL(string: "feresa://app/model/current.stl")!)
        )

        handler.webView(WKWebView(frame: .zero), start: task)

        XCTAssertNil(task.error)
        XCTAssertTrue(task.finished)
        XCTAssertEqual((task.response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertEqual(task.receivedData, modelData)
    }

    func testCustomSchemeRejectsUnexpectedHost() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let handler = ViewerSchemeHandler(viewerDirectory: root)
        let task = RecordingSchemeTask(
            request: URLRequest(url: URL(string: "feresa://untrusted/viewer/index.html")!)
        )

        handler.webView(WKWebView(frame: .zero), start: task)

        XCTAssertNotNil(task.error)
        XCTAssertFalse(task.finished)
    }

    func testWebKitFetchReportsCustomSchemeResponseAsOK() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let viewerDirectory = root.appendingPathComponent("viewer", isDirectory: true)
        try FileManager.default.createDirectory(at: viewerDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let index = viewerDirectory.appendingPathComponent("index.html")
        try Data("<html><body>ready</body></html>".utf8).write(to: index)
        let model = root.appendingPathComponent("part.stl")
        let modelData = Data("solid test\nendsolid test\n".utf8)
        try modelData.write(to: model)

        let handler = ViewerSchemeHandler(viewerDirectory: viewerDirectory)
        handler.setCurrentModelURL(model)
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(handler, forURLScheme: "feresa")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let navigationFinished = expectation(description: "custom-scheme page loaded")
        let navigationWaiter = NavigationWaiter(expectation: navigationFinished)
        webView.navigationDelegate = navigationWaiter
        webView.load(URLRequest(url: URL(string: "feresa://app/viewer/index.html")!))

        await fulfillment(of: [navigationFinished], timeout: 5)
        XCTAssertNil(navigationWaiter.error)

        let value = try await webView.callAsyncJavaScript(
            """
            const response = await fetch('feresa://app/model/current.stl');
            const bytes = await response.arrayBuffer();
            return { ok: response.ok, status: response.status, size: bytes.byteLength };
            """,
            arguments: [:],
            in: nil,
            contentWorld: .page
        )
        let result = try XCTUnwrap(value as? [String: Any])
        XCTAssertEqual(result["ok"] as? Bool, true)
        XCTAssertEqual(result["status"] as? Int, 200)
        XCTAssertEqual(result["size"] as? Int, modelData.count)
    }
}

private final class RecordingSchemeTask: NSObject, WKURLSchemeTask {
    let request: URLRequest
    private(set) var response: URLResponse?
    private(set) var receivedData = Data()
    private(set) var error: Error?
    private(set) var finished = false

    init(request: URLRequest) {
        self.request = request
    }

    func didReceive(_ response: URLResponse) {
        self.response = response
    }

    func didReceive(_ data: Data) {
        receivedData.append(data)
    }

    func didFinish() {
        finished = true
    }

    func didFailWithError(_ error: Error) {
        self.error = error
    }
}

@MainActor
private final class NavigationWaiter: NSObject, WKNavigationDelegate {
    let expectation: XCTestExpectation
    private(set) var error: Error?

    init(expectation: XCTestExpectation) {
        self.expectation = expectation
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        expectation.fulfill()
    }

    func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation!,
        withError error: Error
    ) {
        self.error = error
        expectation.fulfill()
    }
}
