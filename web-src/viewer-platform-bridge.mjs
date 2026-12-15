// SPDX-License-Identifier: AGPL-3.0-only

/**
 * Delivers viewer events to the native host without coupling the renderer to
 * Android WebView. Android exposes synchronous JavaScript-interface methods;
 * WKWebView exposes named script message handlers.
 */
export function createViewerPlatformBridge(hostWindow = globalThis.window) {
    function emit(name, payload) {
        const androidMethod = hostWindow?.AndroidBridge?.[name];
        if (typeof androidMethod === "function") {
            if (payload === undefined) androidMethod.call(hostWindow.AndroidBridge);
            else androidMethod.call(hostWindow.AndroidBridge, payload);
            return true;
        }

        const iosHandler = hostWindow?.webkit?.messageHandlers?.[name];
        if (typeof iosHandler?.postMessage === "function") {
            // WKScriptMessage requires a property-list-compatible payload and
            // does not accept JavaScript undefined.
            iosHandler.postMessage(payload === undefined ? true : payload);
            return true;
        }
        return false;
    }

    return {
        onReady: () => emit("onReady"),
        onError: (message) => emit("onError", String(message)),
        onCameraState: (payload) => emit("onCameraState", payload),
        onSceneState: (payload) => emit("onSceneState", payload),
        onObjectSelected: (payload) => emit("onObjectSelected", payload),
        onToolpathSelection: (payload) => emit("onToolpathSelection", payload),
        onToolpathRendered: (segmentCount) => emit("onToolpathRendered", Number(segmentCount)),
    };
}
