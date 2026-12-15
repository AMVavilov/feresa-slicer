// SPDX-License-Identifier: AGPL-3.0-only
import XCTest
@testable import FeresaSlicer

final class SupportedModelFormatTests: XCTestCase {
    func testRecognizesSupportedExtensionsCaseInsensitively() {
        XCTAssertEqual(SupportedModelFormat(fileURL: URL(fileURLWithPath: "/tmp/model.STL")), .stl)
        XCTAssertEqual(SupportedModelFormat(fileURL: URL(fileURLWithPath: "/tmp/model.obj")), .obj)
        XCTAssertEqual(SupportedModelFormat(fileURL: URL(fileURLWithPath: "/tmp/project.3MF")), .threeMF)
        XCTAssertEqual(SupportedModelFormat(fileURL: URL(fileURLWithPath: "/tmp/job.gcode")), .gcode)
    }

    func testRejectsUnrelatedFiles() {
        XCTAssertNil(SupportedModelFormat(fileURL: URL(fileURLWithPath: "/tmp/photo.png")))
    }

    func testOnlySTLIsDirectlyLoadableUntilNativeConversionIsConnected() {
        XCTAssertTrue(SupportedModelFormat.stl.supportsDirectViewerLoading)
        XCTAssertFalse(SupportedModelFormat.obj.supportsDirectViewerLoading)
        XCTAssertFalse(SupportedModelFormat.threeMF.supportsDirectViewerLoading)
        XCTAssertFalse(SupportedModelFormat.gcode.supportsDirectViewerLoading)
    }

    func testVersionedRelativeManifestRoundTrips() throws {
        let model = PersistedImportedModel(
            id: UUID(),
            displayName: "part.STL",
            storedFilename: "5ee64a11-256f-46a7-8857-11d494087c53.stl",
            format: .stl
        )
        let manifest = ModelLibraryManifest(models: [model])

        let data = try JSONEncoder().encode(manifest)
        XCTAssertEqual(try JSONDecoder().decode(ModelLibraryManifest.self, from: data), manifest)
        XCTAssertEqual(manifest.version, ModelLibraryManifest.currentVersion)
    }

    @MainActor
    func testImportedModelLibrarySurvivesRelaunch() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let sourceDirectory = root.appendingPathComponent("Incoming", isDirectory: true)
        let appSupport = root.appendingPathComponent("ApplicationSupport", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let source = sourceDirectory.appendingPathComponent("part.STL")
        try Data("solid test\nendsolid test\n".utf8).write(to: source)

        let firstLaunch = AppModel(applicationSupportDirectory: appSupport)
        await firstLaunch.importDocuments(from: [source])
        XCTAssertNil(firstLaunch.importErrorMessage)
        XCTAssertEqual(firstLaunch.models.map(\.displayName), ["part.STL"])

        let secondLaunch = AppModel(applicationSupportDirectory: appSupport)
        XCTAssertEqual(secondLaunch.models.map(\.displayName), ["part.STL"])
        XCTAssertEqual(secondLaunch.selectedModel?.displayName, "part.STL")
    }
}
