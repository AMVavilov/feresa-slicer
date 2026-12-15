// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

enum CameraPreset: String, CaseIterable, Identifiable {
    case isometric
    case top
    case bottom
    case front
    case back
    case left
    case right

    var id: String { rawValue }

    var title: String {
        switch self {
        case .isometric: String(localized: "Isometric")
        case .top: String(localized: "Top")
        case .bottom: String(localized: "Bottom")
        case .front: String(localized: "Front")
        case .back: String(localized: "Back")
        case .left: String(localized: "Left")
        case .right: String(localized: "Right")
        }
    }
}

struct CameraPresetRequest: Equatable {
    let sequence: Int
    let preset: CameraPreset

    static let initial = CameraPresetRequest(sequence: 0, preset: .isometric)

    func next(_ preset: CameraPreset) -> CameraPresetRequest {
        CameraPresetRequest(sequence: sequence + 1, preset: preset)
    }
}

struct ViewerSceneConfiguration: Equatable {
    let darkAppearance: Bool
    let bedWidth: Double
    let bedDepth: Double
    let cameraRequest: CameraPresetRequest

    static let initial = ViewerSceneConfiguration(
        darkAppearance: false,
        bedWidth: 220,
        bedDepth: 220,
        cameraRequest: .initial
    )

    func javaScript(includeCamera: Bool) -> String {
        let darkValue = darkAppearance ? "true" : "false"
        var script = "window.FeresaSlicerViewer?.setTheme(\(darkValue));"
        script += "window.FeresaSlicerViewer?.setBed(\(bedWidth), \(bedDepth));"
        script += "window.FeresaSlicerViewer?.updateTransform({"
        script += "positionX:\(bedWidth / 2),positionY:\(bedDepth / 2),positionZ:0});"
        if includeCamera {
            script += "window.FeresaSlicerViewer?.setCameraView('\(cameraRequest.preset.rawValue)');"
        }
        return script
    }
}

struct ViewerSceneState: Equatable {
    let insideBed: Bool
    let width: Double
    let depth: Double
    let height: Double

    static let empty = ViewerSceneState(insideBed: true, width: 0, depth: 0, height: 0)
}
