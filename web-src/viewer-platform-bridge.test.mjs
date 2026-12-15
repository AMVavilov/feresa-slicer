// SPDX-License-Identifier: AGPL-3.0-only
import assert from "node:assert/strict";
import test from "node:test";

import { createViewerPlatformBridge } from "./viewer-platform-bridge.mjs";

test("Android bridge remains the first-choice event target", () => {
    const events = [];
    const hostWindow = {
        AndroidBridge: {
            onReady: () => events.push(["android-ready"]),
            onSceneState: (payload) => events.push(["android-scene", payload]),
        },
        webkit: {
            messageHandlers: {
                onReady: { postMessage: (payload) => events.push(["ios-ready", payload]) },
                onSceneState: { postMessage: (payload) => events.push(["ios-scene", payload]) },
            },
        },
    };

    const bridge = createViewerPlatformBridge(hostWindow);
    bridge.onReady();
    bridge.onSceneState('{"insideBed":true}');

    assert.deepEqual(events, [
        ["android-ready"],
        ["android-scene", '{"insideBed":true}'],
    ]);
});

test("WKWebView receives the same payloads when Android is absent", () => {
    const events = [];
    const hostWindow = {
        webkit: {
            messageHandlers: {
                onReady: { postMessage: (payload) => events.push(["ready", payload]) },
                onError: { postMessage: (payload) => events.push(["error", payload]) },
                onToolpathRendered: { postMessage: (payload) => events.push(["rendered", payload]) },
            },
        },
    };

    const bridge = createViewerPlatformBridge(hostWindow);
    bridge.onReady();
    bridge.onError(new Error("broken"));
    bridge.onToolpathRendered("42");

    assert.deepEqual(events, [
        ["ready", true],
        ["error", "Error: broken"],
        ["rendered", 42],
    ]);
});

test("missing native handlers are harmless", () => {
    const bridge = createViewerPlatformBridge({});
    assert.equal(bridge.onReady(), false);
    assert.equal(bridge.onSceneState("{}"), false);
});
