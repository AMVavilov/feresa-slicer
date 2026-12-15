// SPDX-License-Identifier: AGPL-3.0-only
import XCTest
@testable import FeresaSlicer

final class SliceTests: XCTestCase {
    let engine = Slicing.shared
    let profile = Settings(printer: "Prusa MK3S 0.4 nozzle", filament: "Generic PLA @Prusa",
                           process: "0.20mm Speed @MK3S 0.4")
    func fixture(_ name: String) throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: nil))
    }
    func verify(_ name: String) async throws {
        let catalog = try await engine.catalog(profile.printer)
        XCTAssertTrue(catalog["filaments"]?.contains(profile.filament) == true)
        let part = try await engine.load(fixture(name))
        let result = try await engine.slice(part, settings: profile) { _, _ in }
        XCTAssertEqual(result.layers, 50)
        let code = try String(contentsOf: result.url, encoding: .utf8)
        XCTAssertTrue(code.contains("total layer number: 50"))
        XCTAssertTrue(code.contains("; max_z_height: 10.00"))
        XCTAssertTrue(code.contains("G1 X") && code.contains(" E"))
        XCTAssertTrue(code.contains("filament_type = PLA"))
    }
    func testSTL() async throws { try await verify("cube-10mm.stl") }
    func testMultipart3MF() async throws { try await verify("multipart.3mf") }
    func testOBJ() async throws { try await verify("cube.obj") }
    func testControlsAndReset() async throws {
        let part = try await engine.load(fixture("cube-10mm.stl"))
        var modified = profile
        modified.height = 10
        modified.infill = 30
        modified.supports = 1
        modified.walls = 3
        let result = try await engine.slice(part, settings: modified) { _, _ in }
        XCTAssertGreaterThan(result.layers, 90)
        let code = try String(contentsOf: result.url, encoding: .utf8)
        for key in ["sparse_infill_density = 30%", "layer_height = 0.1", "wall_loops = 3", "enable_support = 1"] {
            XCTAssertTrue(code.contains("; " + key), key)
        }
        try await verify("cube-10mm.stl")
    }
    func testInvalidInput() async throws {
        let bad = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".3mf")
        defer { try? FileManager.default.removeItem(at: bad) }
        try Data("bad".utf8).write(to: bad)
        do { _ = try await engine.load(bad); XCTFail("Accepted invalid model") } catch {}
    }
}
