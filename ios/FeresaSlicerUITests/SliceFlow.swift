// SPDX-License-Identifier: AGPL-3.0-only
import XCTest

final class SliceFlow: XCTestCase {
    func testOpenMultipartAndExport() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(en)","-AppleLocale","en_US",
            "-orca.printer","Prusa MK3S 0.4 nozzle", "-orca.filament","Generic PLA @Prusa",
            "-orca.process","0.20mm Speed @MK3S 0.4"]
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "multipart", withExtension: "3mf"))
        app.open(fixture)
        XCTAssertTrue(app.staticTexts["multipart.3mf"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.buttons["Slice"].waitForExistence(timeout: 60))
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertTrue(app.staticTexts["Within print bed"].waitForExistence(timeout: 25))
        capture("Model")
        app.buttons["Slice"].tap()
        let button = app.buttons["slice"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        XCTAssertTrue(button.isEnabled)
        capture("Settings")
        button.tap()
        let export = app.buttons["export"]
        XCTAssertTrue(export.waitForExistence(timeout: 40))
        XCTAssertTrue(app.staticTexts["50 layers"].exists)
        capture("Result")
        export.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 8)
                      || app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'multipart'")).count > 1
                      || app.buttons["Save to Files"].exists)
        capture("Export")
    }
}
