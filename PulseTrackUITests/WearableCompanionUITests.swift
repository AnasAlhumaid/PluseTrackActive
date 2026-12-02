import XCTest

final class WearableCompanionUITests: XCTestCase {
    @MainActor
    func testEnglishSetupDoesNotPromiseFullIntegrationOrFakeInstallation() {
        let app = launch(language: "en", locale: "en_US")
        XCTAssertTrue(app.staticTexts["Wear OS · Experimental"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Full sleep, HRV")).firstMatch.exists)
        app.swipeUp()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "not published yet")).firstMatch.exists)
        XCTAssertFalse(app.buttons["companion.connect"].exists)
        attach(app, name: "companion-setup-en")
    }

    @MainActor
    func testArabicSetup() {
        let app = launch(language: "ar", locale: "ar_SA")
        XCTAssertTrue(app.staticTexts["Wear OS · تجريبي"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "شاومي وأنظمة")).firstMatch.exists)
        app.swipeUp()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "لم يُنشر بعد")).firstMatch.exists)
        XCTAssertFalse(app.buttons["companion.connect"].exists)
        attach(app, name: "companion-setup-ar")
    }

    @MainActor private func launch(language: String, locale: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ScreenshotMode", "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        let link = app.buttons["companion.open"]
        XCTAssertTrue(link.waitForExistence(timeout: 8))
        link.tap()
        return app
    }

    @MainActor private func attach(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
