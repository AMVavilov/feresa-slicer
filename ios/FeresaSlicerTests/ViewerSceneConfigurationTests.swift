// SPDX-License-Identifier: AGPL-3.0-only
import XCTest
@testable import FeresaSlicer

final class ViewerSceneConfigurationTests: XCTestCase {
    func testColdStartReplayIncludesThemeBedAndCameraBeforeModelLoad() {
        let configuration = ViewerSceneConfiguration(
            darkAppearance: true,
            bedWidth: 256,
            bedDepth: 256,
            cameraRequest: CameraPresetRequest(sequence: 4, preset: .top)
        )

        let script = configuration.javaScript(includeCamera: true)
        XCTAssertEqual(
            script,
            "window.FeresaSlicerViewer?.setTheme(true);"
                + "window.FeresaSlicerViewer?.setBed(256.0, 256.0);"
                + "window.FeresaSlicerViewer?.updateTransform({"
                + "positionX:128.0,positionY:128.0,positionZ:0});"
                + "window.FeresaSlicerViewer?.setCameraView('top');"
        )
    }

    func testOrdinaryStateUpdateDoesNotOverwriteFreeCamera() {
        let script = ViewerSceneConfiguration.initial.javaScript(includeCamera: false)
        XCTAssertFalse(script.contains("setCameraView"))
        XCTAssertTrue(script.contains("setTheme(false)"))
        XCTAssertTrue(script.contains("setBed(220.0, 220.0)"))
        XCTAssertTrue(script.contains("positionX:110.0,positionY:110.0"))
    }
}
