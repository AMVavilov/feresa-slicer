// SPDX-License-Identifier: AGPL-3.0-only
import XCTest
@testable import FeresaSlicer

final class OpenSourceDocumentTests: XCTestCase {
    func testBundledLicenseContainsAGPLVersionThree() throws {
        let license = try OpenSourceDocument.license.text()

        XCTAssertTrue(license.contains("GNU AFFERO GENERAL PUBLIC LICENSE"))
        XCTAssertTrue(license.contains("Version 3"))
    }

    func testBundledNoticesDescribeCurrentIOSEngineStatus() throws {
        let notices = try OpenSourceDocument.notices.text()

        XCTAssertTrue(notices.contains("OrcaSlicer"))
        XCTAssertTrue(notices.contains("6fc2e14b9a222301f4432cee26d7ab37d3be86d0"))
        XCTAssertTrue(notices.contains("19503506f8496ec164b534007d46f7f82207079e"))
        XCTAssertTrue(notices.contains("OrcaCore static library"))
        XCTAssertFalse(notices.contains("does not link or ship"))
        XCTAssertFalse(notices.contains("App Store compatible"))
    }
}
