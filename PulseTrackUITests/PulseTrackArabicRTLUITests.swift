//
//  PulseTrackArabicRTLUITests.swift
//  PulseTrackUITests
//
//  Arabic / Saudi locale / RTL validation for Readiness V2 surfaces.
//  Screenshots are XCTest attachments only and are not repository fixtures.
//

import XCTest

final class PulseTrackArabicRTLUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testArabicRTLWatchReadinessDefaultDynamicType() throws {
        let app = launchArabicApp()
        assertWatchReadinessHero(in: app, expectScore: true)
        openBreakdown(in: app, expectWatchFactors: true)
        assertWidgetPreview(in: app)
        saveScreenshot(name: "ar_rtl_watch_default")
    }

    @MainActor
    func testArabicRTLWatchReadinessLargerDynamicType() throws {
        let app = launchArabicApp(contentSize: "UICTContentSizeCategoryAccessibilityM")
        assertWatchReadinessHero(in: app, expectScore: true)
        openBreakdown(in: app, expectWatchFactors: true)
        saveScreenshot(name: "ar_rtl_watch_ax_m")
    }

    @MainActor
    func testArabicRTLMissingReadiness() throws {
        let app = launchArabicApp(extra: ["-ScreenshotMissingReadiness"])
        assertWatchReadinessHero(in: app, expectScore: false)
        XCTAssertTrue(app.staticTexts["readiness.headline"].label.contains("بيانات"))
        openBreakdown(in: app, expectWatchFactors: false)
        saveScreenshot(name: "ar_rtl_missing")
    }

    @MainActor
    func testArabicRTLLoadOnlyMissingSleep() throws {
        let app = launchArabicApp(extra: ["-ScreenshotLoadOnly"])
        assertWatchReadinessHero(in: app, expectScore: false)
        XCTAssertTrue(app.staticTexts["readiness.headline"].label.contains("بيانات"))
        let detail = app.staticTexts["readiness.detail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertTrue(
            detail.label.contains("النشاط السابق وحده") || detail.label.contains("لا يمكن تقدير"),
            "Load-only copy should explain that activity is not enough"
        )
        XCTAssertFalse(detail.label.contains("النوم والنشاط الأخير قريبان"))
        XCTAssertTrue(detail.label.contains("صحتي") || detail.label.contains("النوم"))

        let why = app.staticTexts["readiness.why"]
        if why.isHittable {
            why.tap()
        } else {
            app.buttons["readiness.card"].tap()
        }
        let done = app.navigationBars.buttons["تم"]
        XCTAssertTrue(done.waitForExistence(timeout: 6), "Breakdown sheet should present")
        app.swipeUp()
        let load = factorRow(in: app, id: "recentLoad")
        let loadTitle = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "نشاطك في آخر")).firstMatch
        XCTAssertTrue(
            load.waitForExistence(timeout: 5) || loadTitle.waitForExistence(timeout: 2),
            "Recent-activity factor should remain visible"
        )
        let loadLabel = load.exists ? load.label : loadTitle.label
        XCTAssertFalse(loadLabel.contains("تسهم بنسبة 100"))
        XCTAssertFalse(loadLabel.contains("× المعتاد"))
        XCTAssertTrue(loadLabel.contains("لا يكفي") || loadLabel.contains("نشاطك"))
        saveScreenshot(name: "ar_rtl_load_only")
        if done.exists { done.tap() }
    }

    @MainActor
    func testArabicRTLIPhoneOnlyReadiness() throws {
        let app = launchArabicApp(extra: ["-ScreenshotIPhone"])
        assertWatchReadinessHero(in: app, expectScore: true)
        openBreakdown(in: app, expectWatchFactors: false)
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Apple Watch")).firstMatch.waitForExistence(timeout: 5)
                || app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "الساعة")).firstMatch.exists
        )
        saveScreenshot(name: "ar_rtl_iphone")
    }

    @MainActor
    private func launchArabicApp(
        extra: [String] = [],
        contentSize: String? = nil
    ) -> XCUIApplication {
        let app = XCUIApplication()
        var args = [
            "-ScreenshotMode",
            "-AppleLanguages", "(ar)",
            "-AppleLocale", "ar_SA",
        ]
        args.append(contentsOf: extra)
        if let contentSize {
            args.append(contentsOf: ["-UIPreferredContentSizeCategoryName", contentSize])
        }
        app.launchArguments = args
        app.launch()
        return app
    }

    @MainActor
    private func assertWatchReadinessHero(in app: XCUIApplication, expectScore: Bool) {
        let headline = app.staticTexts["readiness.headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 15), "Arabic readiness headline should load")
        XCTAssertFalse(headline.label.isEmpty)
        XCTAssertFalse(headline.label.contains("High readiness"))
        XCTAssertFalse(headline.label.contains("Why this score"))

        let why = app.staticTexts["readiness.why"]
        XCTAssertTrue(why.waitForExistence(timeout: 5))
        XCTAssertEqual(why.label, "لماذا هذه الدرجة؟")

        let score = app.staticTexts["readiness.score"]
        XCTAssertTrue(score.waitForExistence(timeout: 5))
        if expectScore {
            XCTAssertFalse(score.label.contains("--"))
        }

        let confidence = app.staticTexts["readiness.confidence"]
        if confidence.waitForExistence(timeout: 5) {
            XCTAssertFalse(confidence.label.contains("High confidence"))
            XCTAssertFalse(confidence.label.contains("Medium confidence"))
            XCTAssertFalse(score.frame.intersects(confidence.frame))
        }

        XCTAssertGreaterThan(score.frame.midX, headline.frame.midX, "RTL should place the score ring to the trailing/right side")
        assertFitsOnScreen(headline, in: app)
        assertFitsOnScreen(why, in: app)
        assertFitsOnScreen(score, in: app)

        let card = app.buttons["readiness.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let cardLabel = card.label
        XCTAssertFalse(cardLabel.contains("Readiness"))
        XCTAssertFalse(cardLabel.contains("Why this score"))
        XCTAssertTrue(cardLabel.contains("الجاهزية") || cardLabel.contains("جاهزية"))
    }

    @MainActor
    private func openBreakdown(in app: XCUIApplication, expectWatchFactors: Bool) {
        let why = app.staticTexts["readiness.why"]
        XCTAssertTrue(why.waitForExistence(timeout: 5))
        if why.isHittable {
            why.tap()
        } else {
            app.buttons["readiness.card"].tap()
        }

        let done = app.navigationBars.buttons["تم"]
        let sheetTitle = app.navigationBars["لماذا هذه الدرجة"]
        XCTAssertTrue(
            done.waitForExistence(timeout: 6) || sheetTitle.waitForExistence(timeout: 2),
            "Breakdown sheet should present in Arabic"
        )

        let sleep = factorRow(in: app, id: "sleep")
        XCTAssertTrue(sleep.waitForExistence(timeout: 5), "Sleep factor row should exist")
        assertFitsOnScreen(sleep, in: app)
        XCTAssertGreaterThan(sleep.frame.height, 40)
        XCTAssertFalse(sleep.label.contains("Sleep is not included"))
        XCTAssertFalse(sleep.label.contains("HRV"))

        if expectWatchFactors {
            let hrv = factorRow(in: app, id: "hrv")
            let rhr = factorRow(in: app, id: "restingHR")
            XCTAssertTrue(hrv.waitForExistence(timeout: 3), "HRV factor row should exist in Watch mode")
            XCTAssertTrue(rhr.waitForExistence(timeout: 3), "RHR factor row should exist in Watch mode")
            XCTAssertTrue(hrv.label.contains("تقلب") || hrv.label.contains("النبض"))
            XCTAssertFalse(hrv.label.hasPrefix("HRV"))
            assertFitsOnScreen(hrv, in: app)
            assertFitsOnScreen(rhr, in: app)
        } else {
            XCTAssertFalse(factorRow(in: app, id: "hrv").exists)
            XCTAssertFalse(factorRow(in: app, id: "restingHR").exists)
        }

        let load = factorRow(in: app, id: "recentLoad")
        XCTAssertTrue(load.waitForExistence(timeout: 3))
        assertFitsOnScreen(load, in: app)

        saveScreenshot(name: "ar_rtl_breakdown")
        if done.exists {
            done.tap()
        } else {
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    private func factorRow(in app: XCUIApplication, id: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: "readiness.factor.\(id)")
            .firstMatch
    }

    @MainActor
    private func assertWidgetPreview(in app: XCUIApplication) {
        let preview = app.buttons["معاينة الودجت"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        preview.tap()

        let screen = app.scrollViews["preview.screen"].firstMatch
        XCTAssertTrue(
            screen.waitForExistence(timeout: 8) || app.otherElements["preview.screen"].waitForExistence(timeout: 2),
            "Widget preview screen should open"
        )

        let small = app.descendants(matching: .any).matching(identifier: "preview.small").firstMatch
        let medium = app.descendants(matching: .any).matching(identifier: "preview.medium").firstMatch
        _ = small.waitForExistence(timeout: 3)
        _ = medium.waitForExistence(timeout: 1)
        if small.exists {
            XCTAssertGreaterThan(small.frame.height, 8)
        }
        if medium.exists {
            XCTAssertLessThanOrEqual(medium.frame.maxX, app.frame.maxX + 12)
        }

        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label == %@", "Widget Preview")).firstMatch.exists)
        saveScreenshot(name: "ar_rtl_widget_preview")
        app.navigationBars.buttons.firstMatch.tap()
    }

    @MainActor
    private func assertFitsOnScreen(_ element: XCUIElement, in app: XCUIApplication) {
        let frame = element.frame
        guard !frame.isEmpty else { return }
        XCTAssertGreaterThan(frame.width, 8)
        XCTAssertGreaterThan(frame.height, 8)
        XCTAssertLessThanOrEqual(frame.maxX, app.frame.maxX + 4, "\(element.identifier) should not overflow trailing edge")
        XCTAssertGreaterThanOrEqual(frame.minX, app.frame.minX - 4, "\(element.identifier) should not overflow leading edge")
    }

    private func saveScreenshot(name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
