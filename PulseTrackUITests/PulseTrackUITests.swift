//
//  PulseTrackUITests.swift
//  PulseTrack
//

import XCTest

final class PulseTrackUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Launches with mock Health data, scrolls the dashboard, saves 3 PNGs for App Store.
    @MainActor
    func testCaptureAppStoreScreenshots() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ScreenshotMode"]
        app.launch()

        let headline = app.staticTexts["readiness.headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 15), "Mock data should load")

        let scroll = app.scrollViews["dashboard.scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))

        saveScreenshot(name: "simulator_01_top")

        scroll.swipeUp()
        sleep(1)
        saveScreenshot(name: "simulator_02_mid")

        scroll.swipeUp()
        sleep(1)
        saveScreenshot(name: "simulator_03_bottom")
    }

    private func saveScreenshot(name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
