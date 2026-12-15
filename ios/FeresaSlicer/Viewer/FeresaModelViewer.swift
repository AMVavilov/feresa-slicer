// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI
import WebKit

struct FeresaModelViewer: UIViewRepresentable {
    let model: ImportedModel?
    let darkAppearance: Bool
    let bedWidth: Double
    let bedDepth: Double
    let cameraRequest: CameraPresetRequest
    @Binding var sceneState: ViewerSceneState
    @Binding var errorMessage: String?

    func makeCoordinator() -> Coordinator {
        Coordinator(sceneState: $sceneState, errorMessage: $errorMessage)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.preferences.isElementFullscreenEnabled = false
        guard let schemeHandler = ViewerSchemeHandler() else {
            preconditionFailure("Bundled viewer resources are missing")
        }
        configuration.setURLSchemeHandler(schemeHandler, forURLScheme: "feresa")
        for name in Coordinator.messageNames {
            configuration.userContentController.add(context.coordinator, name: name)
        }

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = true
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.navigationDelegate = context.coordinator
        context.coordinator.webView = webView
        context.coordinator.schemeHandler = schemeHandler
        context.coordinator.lastModelID = model?.id
        context.coordinator.hasViewableModel = viewableModelURL != nil
        context.coordinator.updateSceneConfiguration(
            darkAppearance: darkAppearance,
            bedWidth: bedWidth,
            bedDepth: bedDepth,
            cameraRequest: cameraRequest
        )
        schemeHandler.setCurrentModelURL(viewableModelURL)

        let language = Locale.current.language.languageCode?.identifier == "ru" ? "ru" : "en"
        let theme = darkAppearance ? "dark" : "light"
        let url = URL(string: "feresa://app/viewer/index.html?theme=\(theme)&status=hidden&lang=\(language)")!
        webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.sceneState = $sceneState
        coordinator.errorMessage = $errorMessage
        coordinator.schemeHandler?.setCurrentModelURL(viewableModelURL)
        coordinator.hasViewableModel = viewableModelURL != nil
        coordinator.updateSceneConfiguration(
            darkAppearance: darkAppearance,
            bedWidth: bedWidth,
            bedDepth: bedDepth,
            cameraRequest: cameraRequest
        )

        if coordinator.lastModelID != model?.id {
            coordinator.lastModelID = model?.id
            if sceneState != .empty {
                sceneState = .empty
            }
            errorMessage = nil
            coordinator.loadCurrentModel()
        }
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.evaluateJavaScript("window.FeresaSlicerViewer?.dispose?.();")
        webView.stopLoading()
        for name in Coordinator.messageNames {
            webView.configuration.userContentController.removeScriptMessageHandler(forName: name)
        }
        coordinator.webView = nil
    }

    private var viewableModelURL: URL? {
        model?.format.supportsDirectViewerLoading == true ? model?.localURL : nil
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        static let messageNames = [
            "onReady",
            "onError",
            "onCameraState",
            "onSceneState",
            "onObjectSelected",
            "onToolpathSelection",
            "onToolpathRendered",
        ]

        weak var webView: WKWebView?
        var schemeHandler: ViewerSchemeHandler?
        var sceneState: Binding<ViewerSceneState>
        var errorMessage: Binding<String?>
        var lastModelID: UUID?
        var hasViewableModel = false
        private var desiredSceneConfiguration = ViewerSceneConfiguration.initial
        private var isReady = false

        init(sceneState: Binding<ViewerSceneState>, errorMessage: Binding<String?>) {
            self.sceneState = sceneState
            self.errorMessage = errorMessage
        }

        nonisolated func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            Task { @MainActor in
                handle(message)
            }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            isReady = false
            webView.reload()
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url,
                  url.scheme == "feresa",
                  url.host == "app"
            else {
                return .cancel
            }
            return .allow
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            errorMessage.wrappedValue = error.localizedDescription
        }

        func webView(
            _ webView: WKWebView,
            didFail navigation: WKNavigation!,
            withError error: Error
        ) {
            errorMessage.wrappedValue = error.localizedDescription
        }

        private func handle(_ message: WKScriptMessage) {
            switch message.name {
            case "onReady":
                isReady = true
                applySceneConfiguration(includeCamera: true)
                loadCurrentModel()
            case "onSceneState":
                guard let json = message.body as? String,
                      let data = json.data(using: .utf8),
                      let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else { return }
                let minimumX = payload["minimumX"] as? Double ?? 0
                let maximumX = payload["maximumX"] as? Double ?? 0
                let minimumY = payload["minimumY"] as? Double ?? 0
                let maximumY = payload["maximumY"] as? Double ?? 0
                let nextSceneState = ViewerSceneState(
                    insideBed: payload["insideBed"] as? Bool ?? false,
                    width: maximumX - minimumX,
                    depth: maximumY - minimumY,
                    height: payload["height"] as? Double ?? 0
                )
                if sceneState.wrappedValue != nextSceneState {
                    sceneState.wrappedValue = nextSceneState
                }
                errorMessage.wrappedValue = nil
            case "onError":
                if let error = message.body as? String {
                    errorMessage.wrappedValue = error
                    print("Feresa viewer: \(error)")
                }
            default:
                break
            }
        }

        func loadCurrentModel() {
            guard isReady, let webView else { return }
            let script = hasViewableModel
                ? "window.FeresaSlicerViewer?.loadModel(Date.now());"
                : "window.FeresaSlicerViewer?.clearModels();"
            webView.evaluateJavaScript(script)
        }

        func updateSceneConfiguration(
            darkAppearance: Bool,
            bedWidth: Double,
            bedDepth: Double,
            cameraRequest: CameraPresetRequest
        ) {
            let nextConfiguration = ViewerSceneConfiguration(
                darkAppearance: darkAppearance,
                bedWidth: bedWidth,
                bedDepth: bedDepth,
                cameraRequest: cameraRequest
            )
            let cameraChanged = desiredSceneConfiguration.cameraRequest.sequence
                != cameraRequest.sequence
            let configurationChanged = desiredSceneConfiguration != nextConfiguration
            desiredSceneConfiguration = nextConfiguration
            guard isReady, configurationChanged else { return }
            applySceneConfiguration(includeCamera: cameraChanged)
        }

        private func applySceneConfiguration(includeCamera: Bool) {
            guard let webView else { return }
            webView.evaluateJavaScript(
                desiredSceneConfiguration.javaScript(includeCamera: includeCamera)
            )
        }
    }
}
