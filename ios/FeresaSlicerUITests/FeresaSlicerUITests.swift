// SPDX-License-Identifier: AGPL-3.0-only
import XCTest

@MainActor
final class FeresaSlicerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
    }

    func testCompactNavigationShowsVersionAndReturnsToWorkspace() throws {
        let app = launchApp()

        guard app.tabBars.firstMatch.waitForExistence(timeout: 3) else {
            throw XCTSkip("Compact-width navigation is covered on the iPhone destination.")
        }

        let modelTab = app.tabBars.buttons["Model"]
        XCTAssertTrue(modelTab.waitForExistence(timeout: 10))

        let menuTab = app.tabBars.buttons["Menu"]
        XCTAssertTrue(menuTab.exists)
        menuTab.tap()
        XCTAssertTrue(app.staticTexts["Version"].waitForExistence(timeout: 5))

        modelTab.tap()
        XCTAssertTrue(app.buttons["Open model"].waitForExistence(timeout: 5))
    }

    func testRegularWidthSidebarShowsVersionAndReturnsToWorkspace() throws {
        let app = launchApp()

        if app.tabBars.firstMatch.waitForExistence(timeout: 3) {
            throw XCTSkip("Regular-width navigation is covered on the iPad destination.")
        }

        let menuButton = app.buttons["Menu"]
        XCTAssertTrue(menuButton.waitForExistence(timeout: 10))
        menuButton.tap()
        XCTAssertTrue(app.staticTexts["Version"].waitForExistence(timeout: 5))

        let modelButton = app.buttons["Model"]
        XCTAssertTrue(modelButton.waitForExistence(timeout: 5))
        modelButton.tap()
        XCTAssertTrue(app.buttons["Open model"].waitForExistence(timeout: 5))
    }

    func testWorkspaceSurvivesLandscapeAndPortraitRotation() {
        let app = launchApp()
        XCTAssertTrue(waitForOpenModelButton(in: app, timeout: 10))

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(waitForWindow(app, toBeLandscape: true, timeout: 8))
        XCTAssertTrue(waitForOpenModelButton(in: app, timeout: 8))

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(waitForWindow(app, toBeLandscape: false, timeout: 8))
        XCTAssertTrue(waitForOpenModelButton(in: app, timeout: 8))
    }

    func testOpenWithSTLImportsAndSelectsTheDocument() throws {
        let fixtureURL = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "cube-10mm", withExtension: "stl")
        )
        let app = configuredApplication()

        app.open(fixtureURL)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.staticTexts["cube-10mm.stl"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Open model"].waitForExistence(timeout: 5))
    }

    private func launchApp() -> XCUIApplication {
        let app = configuredApplication()
        app.launch()
        return app
    }

    private func configuredApplication() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        return app
    }

    private func waitForWindow(
        _ app: XCUIApplication,
        toBeLandscape expectedLandscape: Bool,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            let frame = app.windows.firstMatch.frame
            if frame.width > 0,
               frame.height > 0,
               (frame.width > frame.height) == expectedLandscape {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        return false
    }

    private func waitForOpenModelButton(
        in app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        let button = app.buttons["workspace.openModel"]
        let predicate = NSPredicate(format: "exists == true AND hittable == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: button)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
