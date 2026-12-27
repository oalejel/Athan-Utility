//
//  Athan_Utility_UITests.swift
//  Athan Utility UITests
//
//  Created by Omar Al-Ejel on 7/15/18.
//  Copyright © 2018 Omar Alejel. All rights reserved.
//

import XCTest

@MainActor
class Athan_Utility_UITests: XCTestCase {

    /// Walks the main feature screens, capturing a hero shot of each step.
    func testScreenshotInteraction() {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Seed deterministic demo state (fixed location, no onboarding / What's New).
        app.launchArguments += ["-UITEST_DEMO"]
        setupSnapshot(app)
        app.launch()

        // 01 — main screen: next prayer, all prayer times, Qibla pointer, day arc
        let settings = app.buttons["settingsButton"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15), "Main screen did not appear")
        snapshot("01Main")

        // 02 — settings
        settings.tap()
        snapshot("02Settings")
        let settingsDone = app.buttons["settingsDoneButton"]
        if settingsDone.waitForExistence(timeout: 5) { settingsDone.tap() }

        // 03 — location
        let location = app.buttons["locationButton"]
        if location.waitForExistence(timeout: 5) {
            location.tap()
            snapshot("03Location")
            let locationDone = app.buttons["locationDoneButton"]
            if locationDone.waitForExistence(timeout: 5) { locationDone.tap() }
        }

        // 04 — calendar (monthly prayer times)
        let calendar = app.buttons["calendarButton"]
        if calendar.waitForExistence(timeout: 5) {
            calendar.tap()
            snapshot("04Calendar")
        }
    }

    /// Walks every screen with dwell time — meant to be screen-recorded into a demo video.
    func testDemoWalkthrough() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments += ["-UITEST_DEMO"]
        app.launch()

        let settings = app.buttons["settingsButton"]
        _ = settings.waitForExistence(timeout: 15)
        sleep(3) // linger on the main screen

        // Discover features → a feature detail → back → done
        let discover = app.buttons["discoverButton"]
        if discover.waitForExistence(timeout: 5) {
            discover.tap(); sleep(3)
            let widgetsRow = app.cells.element(boundBy: 1)
            if widgetsRow.waitForExistence(timeout: 4) {
                widgetsRow.tap(); sleep(3)
                let back = app.navigationBars.buttons.element(boundBy: 0)
                if back.exists { back.tap(); sleep(1) }
            }
            let done = app.buttons["discoverDone"]
            if done.waitForExistence(timeout: 4) { done.tap(); sleep(1) }
        }

        // Settings — scroll through, then back
        settings.tap(); sleep(3)
        app.swipeUp(); sleep(2)
        app.swipeDown(); sleep(1)
        let settingsDone = app.buttons["settingsDoneButton"]
        if settingsDone.waitForExistence(timeout: 5) { settingsDone.tap(); sleep(1) }

        // Location
        let location = app.buttons["locationButton"]
        if location.waitForExistence(timeout: 5) {
            location.tap(); sleep(3)
            let locationDone = app.buttons["locationDoneButton"]
            if locationDone.waitForExistence(timeout: 5) { locationDone.tap(); sleep(1) }
        }

        // Monthly calendar
        let calendar = app.buttons["calendarButton"]
        if calendar.waitForExistence(timeout: 5) {
            calendar.tap(); sleep(4)
        }
        sleep(2)
    }

    /// Discover screens, captured in their own launch: the light-bulb hint has to be
    /// visible to reach them, and it would otherwise sit on top of the main screenshot.
    func testDiscoverScreenshots() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-UITEST_DEMO", "-UITEST_DISCOVER"]
        setupSnapshot(app)
        app.launch()

        let discover = app.buttons["discoverButton"]
        guard discover.waitForExistence(timeout: 15) else {
            XCTFail("Discover hint never appeared")
            return
        }
        discover.tap()
        sleep(1)
        snapshot("05Discover")

        // icon header is cell 0; widgets is the first feature (cell 1)
        let widgetsRow = app.cells.element(boundBy: 1)
        if widgetsRow.waitForExistence(timeout: 4) {
            widgetsRow.tap()
            sleep(1)
            snapshot("06Widgets")
        }
    }

    /// Verifies the fix for the "Ask Siri" sheet suggesting unmatchable phrases: opens
    /// Settings, taps the Siri feature card, and screenshots the resulting sheet so the
    /// corrected phrase list (matching AthanAppShortcuts.appShortcuts verbatim) is visible.
    func testSiriShortcutSheet() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-UITEST_DEMO"]
        setupSnapshot(app)
        app.launch()

        let settings = app.buttons["settingsButton"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15), "Main screen did not appear")
        settings.tap()

        let siriCard = app.buttons["feature_siri"]
        XCTAssertTrue(siriCard.waitForExistence(timeout: 5), "Siri feature card not found in Settings grid")
        siriCard.tap()

        // Locale-independent: the simulator's app-level language (set separately from the
        // OS language by the app's own "Change Language" picker, and can be left in a
        // non-English state by earlier localized-screenshot runs) doesn't affect this —
        // text-matching on "Done" broke here for exactly that reason on the first attempt.
        let sheetDone = app.buttons["siriSheetDoneButton"]
        XCTAssertTrue(sheetDone.waitForExistence(timeout: 5), "Siri shortcut sheet did not appear")

        // fastlane's snapshot() helper only captures when run through the actual `fastlane
        // snapshot` tool (it checks for SIMULATOR_DEVICE_NAME/a screenshots-dir env var and
        // silently no-ops otherwise) — worthless when verifying ad hoc via plain
        // `xcodebuild test`. A raw XCTAttachment always works, in any run context.
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "siri_shortcut_sheet"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}

// MARK: - Two-pane layout (iPhone Duo inner display, iPad)

extension Athan_Utility_UITests {

    /// Taps every control on the two-pane main screen and checks each one opens its
    /// screen and returns to the main screen. Run it with the device open.
    // Reported in Arabic: Settings' Done worked once, then stopped responding on the
    // next visit. Round-trip several times in both directions.
    func testSettingsDoneRepeatedly() {
        for lang in ["ar", "en"] {
            let app = XCUIApplication()
            app.launchArguments += ["-UITEST_DEMO", "-AppleLanguages", "(\(lang))", "-AppleLocale", lang == "ar" ? "ar_SA" : "en_US"]
            app.launch()
            let settings = app.buttons["settingsButton"]
            XCTAssertTrue(settings.waitForExistence(timeout: 20), "\(lang): main screen did not appear")
            for round in 1...4 {
                settings.tap()
                if round == 1 {
                    // Open a Featured tile first, as a real user would have: it then
                    // collapses to a pill (demo seeding starts with all four full size).
                    let tile = app.buttons["feature_widgets"]
                    XCTAssertTrue(tile.waitForExistence(timeout: 5))
                    tile.tap()
                    let close = app.navigationBars.buttons.firstMatch
                    XCTAssertTrue(close.waitForExistence(timeout: 5), "\(lang): widgets sheet did not open")
                    sleep(1)
                    close.tap()
                    sleep(2)
                }
                let done = app.buttons["settingsDoneButton"]
                XCTAssertTrue(done.waitForExistence(timeout: 5), "\(lang) round \(round): settings did not open")
                sleep(1)
                if round == 2 { app.swipeUp(); sleep(1) }
                done.tap()
                let back = settings.waitForExistence(timeout: 5) && settings.isHittable
                if !back { attach(app, "\(lang) stuck round \(round)") }
                XCTAssertTrue(back, "\(lang) round \(round): Done did not return to main")
                if !back { break }
                sleep(1)
            }
            app.terminate()
        }
    }

    // A finger lands near a button, not on the pixel centre XCUITest uses. "تم" is two
    // glyphs, so a tap a few points off missed the bare-text Done and left people stuck
    // in Settings. Tap off-centre, toward the middle of the screen and a little low.
    func testSettingsDoneForgivingTap() {
        for lang in ["ar", "en"] {
            let app = XCUIApplication()
            app.launchArguments += ["-UITEST_DEMO", "-AppleLanguages", "(\(lang))"]
            app.launch()
            let settings = app.buttons["settingsButton"]
            XCTAssertTrue(settings.waitForExistence(timeout: 20))
            for round in 1...3 {
                settings.tap()
                let done = app.buttons["settingsDoneButton"]
                XCTAssertTrue(done.waitForExistence(timeout: 5))
                sleep(1)
                let towardCentre: CGFloat = lang == "ar" ? 16 : -16
                done.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    .withOffset(CGVector(dx: towardCentre, dy: 9)).tap()
                let back = settings.waitForExistence(timeout: 4) && settings.isHittable
                if !back { attach(app, "\(lang) missed round \(round)") }
                XCTAssertTrue(back, "\(lang) round \(round): off-centre tap on Done did nothing")
                if !back { break }
                sleep(1)
            }
            app.terminate()
        }
    }


    // iPad: the big clock replaces the summary tiles; tapping it opens its settings,
    // and every style, numeral and color choice applies live.
    func testLargeClock() throws {
        for lang in (ProcessInfo.processInfo.environment["TOUR_LANGS"].map { $0.split(separator: ",").map(String.init) } ?? ["en", "ar"]) {
            let app = XCUIApplication()
            app.launchArguments += ["-UITEST_DEMO", "-AppleLanguages", "(\(lang))"]
            app.launch()
            let clock = app.descendants(matching: .any)["largeClock"].firstMatch
            guard app.buttons["settingsButton"].waitForExistence(timeout: 20) else { XCTFail("no main screen"); return }
            try XCTSkipUnless(clock.waitForExistence(timeout: 5), "no large clock on this layout")
            sleep(2)
            attach(app, "\(lang) main clock")
            clock.tap()
            XCTAssertTrue(app.buttons["largeClockDoneButton"].waitForExistence(timeout: 5), "clock settings did not open")
            sleep(1)
            attach(app, "\(lang) clock settings")
            for id in ["largeClockStyle_light", "largeClockNumerals_arabic", "largeClockStyle_clear",
                       "largeClockTint_gold", "largeClockNumerals_persian", "largeClockStyle_glass",
                       "largeClockTint_mint", "largeClockNumerals_western", "largeClockStyle_light"] {
                let b = app.buttons[id]
                XCTAssertTrue(b.waitForExistence(timeout: 3), "\(id) missing")
                b.tap()
                usleep(900_000)
                if id == "largeClockNumerals_arabic" || id == "largeClockStyle_clear" { attach(app, "\(lang) \(id)") }
            }
            let digital = app.switches["largeClockDigitalToggle"]
            XCTAssertTrue(digital.waitForExistence(timeout: 3), "digital toggle missing")
            digital.switches.firstMatch.exists ? digital.switches.firstMatch.tap() : digital.tap()
            sleep(1)
            attach(app, "\(lang) light digital")
            app.buttons["largeClockDoneButton"].tap()
            XCTAssertTrue(app.buttons["settingsDoneButton"].waitForExistence(timeout: 5), "did not return to Settings")
            XCTAssertTrue(app.buttons["largeClockSettingsRow"].exists, "Large Clock row missing in Settings")
            app.buttons["settingsDoneButton"].tap()
            XCTAssertTrue(clock.waitForExistence(timeout: 5), "clock gone after settings")
            sleep(2)
            attach(app, "\(lang) main after")
            XCUIDevice.shared.orientation = .landscapeLeft
            sleep(2)
            attach(app, "\(lang) main landscape")
            XCUIDevice.shared.orientation = .portrait
            app.terminate()
        }
    }

    // Not an assertion test: captures every face and second-hand color for review.
    func testClockGallery() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-UITEST_DEMO", "-AppleLanguages", "(en)"]
        app.launch()
        let clock = app.descendants(matching: .any)["largeClock"].firstMatch
        try XCTSkipUnless(clock.waitForExistence(timeout: 20), "no large clock on this layout")
        clock.tap()
        XCTAssertTrue(app.buttons["largeClockDoneButton"].waitForExistence(timeout: 5))
        for style in ProcessInfo.processInfo.environment["GALLERY_NUMERALS_ONLY"] == nil ? ["glass", "light", "clear"] : [] {
            app.buttons["largeClockStyle_\(style)"].tap()
            for tint in ["white", "gold", "mint", "sky", "rose"] {
                app.buttons["largeClockTint_\(tint)"].tap()
                usleep(700_000)
                attach(app, "gallery \(style) \(tint)")
            }
        }
        app.buttons["largeClockTint_white"].tap()
        for numerals in ["arabic", "persian"] {
            app.buttons["largeClockNumerals_\(numerals)"].tap()
            for style in ["glass", "light", "clear"] {
                app.buttons["largeClockStyle_\(style)"].tap()
                usleep(1_200_000)
                attach(app, "gallery \(style) \(numerals)")
            }
        }
    }

    // Not an assertion test: full-screen captures of the main screen in both orientations.
    func testLayoutTour() throws {
        for lang in (ProcessInfo.processInfo.environment["TOUR_LANGS"].map { $0.split(separator: ",").map(String.init) } ?? ["en", "ar"]) {
            let app = XCUIApplication()
            app.launchArguments += ["-UITEST_DEMO", "-AppleLanguages", "(\(lang))"]
            XCUIDevice.shared.orientation = .portrait
            app.launch()
            XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 20))
            sleep(3)
            screen("tour \(lang) portrait")
            XCUIDevice.shared.orientation = .landscapeLeft
            sleep(4)
            screen("tour \(lang) landscape")
            XCUIDevice.shared.orientation = .portrait
            app.terminate()
        }
    }

    // Not an assertion test: walks the Settings list for translation review.
    func testSettingsTour() throws {
        for lang in (ProcessInfo.processInfo.environment["TOUR_LANGS"].map { $0.split(separator: ",").map(String.init) } ?? ["en"]) {
            let app = XCUIApplication()
            app.launchArguments += ["-UITEST_DEMO", "-AppleLanguages", "(\(lang))"]
            XCUIDevice.shared.orientation = .portrait
            app.launch()
            XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 20))
            app.buttons["settingsButton"].tap()
            XCTAssertTrue(app.buttons["settingsDoneButton"].waitForExistence(timeout: 5))
            sleep(1)
            for page in 0..<5 {
                screen("settings \(lang) \(page)")
                app.swipeUp(velocity: .slow)
                sleep(1)
            }
            app.terminate()
        }
    }

    private func screen(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testTwoPaneControls() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments += ["-UITEST_DEMO"]
        app.launch()

        let settings = app.buttons["settingsButton"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20), "Main screen did not appear")
        attach(app, "00 main")
        // Two-pane only: iPad, or an iPhone Duo that is unfolded. A phone (or a folded
        // Duo) shows the single-column screen, which has no summary tiles.
        let methodTile = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Method:")).firstMatch
        try XCTSkipUnless(methodTile.waitForExistence(timeout: 5), "single-column layout")
        if app.buttons["feedbackButton"].exists {
            XCTAssertTrue(app.buttons["duoFeedbackPrompt"].waitForExistence(timeout: 5), "feedback prompt not shown")
        }

        func backToMain(_ step: String) {
            for _ in 0..<5 where !settings.isHittable {
                let done = ["settingsDoneButton", "locationDoneButton", "discoverDone", "calendarCloseButton"]
                    .map { app.buttons[$0] }.first { $0.exists && $0.isHittable }
                if let done { done.tap() } else if app.buttons["Done"].firstMatch.exists {
                    app.buttons["Done"].firstMatch.tap()
                } else {
                    app.swipeDown(velocity: .fast)
                }
                sleep(1)
            }
            XCTAssertTrue(settings.waitForExistence(timeout: 5) && settings.isHittable, "\(step): did not return to main")
        }

        func open(_ element: XCUIElement, _ step: String, expect: XCUIElement? = nil) {
            guard element.waitForExistence(timeout: 5) else { XCTFail("\(step): control missing"); return }
            element.tap()
            sleep(1)
            if let expect { XCTAssertTrue(expect.waitForExistence(timeout: 5), "\(step): destination did not appear") }
            XCTAssertFalse(settings.isHittable, "\(step): tap did nothing")
            attach(app, step)
            backToMain(step)
        }

        open(settings, "01 settings", expect: app.buttons["settingsDoneButton"])
        open(app.buttons["locationButton"], "02 location", expect: app.buttons["locationDoneButton"])
        open(app.buttons["calendarButton"], "03 calendar")

        // Duo feedback: the first-launch prompt sits in the footer, and the envelope
        // falls back to an address alert when no mail account is set up (the simulator).
        if app.buttons["feedbackButton"].waitForExistence(timeout: 3) {
            XCTAssertLessThan(app.buttons["feedbackButton"].frame.maxX,
                              app.buttons["calendarButton"].frame.minX, "envelope not left of calendar")
            app.buttons["feedbackButton"].tap()
            let alert = app.alerts.firstMatch
            if alert.waitForExistence(timeout: 5) {
                XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS 'athan.utility@gmail.com'")).firstMatch.exists)
                sleep(1)
                alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
            } else {
                backToMain("03b feedback mail")
            }
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            sleep(1)
        }

        // Each tile must land with its own setting on screen, not just open Settings.
        // On the Duo the prayer log replaces the Asr tile.
        let hasPrayerLog = app.buttons["prayerLogMore"].waitForExistence(timeout: 3)
        var tiles: [(String, String)] = [("Method", "Calculation Method"), ("Asr", "Madhab"),
                                         ("Athan alerts", "Notifications"), ("Reminders", "Notifications"),
                                         ("High latitude rule", "High Latitude Rule"), ("Adjustments", "Notifications")]
        if hasPrayerLog { tiles.removeAll { $0.0 == "Asr" } }
        for (i, (tile, heading)) in tiles.enumerated() {
            let el = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", tile + ":")).firstMatch
            let step = String(format: "%02d tile %@", 4 + i, tile)
            guard el.waitForExistence(timeout: 5) else { XCTFail("\(step): control missing"); continue }
            el.tap()
            sleep(2)
            let header = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", heading)).firstMatch
            XCTAssertTrue(header.waitForExistence(timeout: 5) && app.windows.firstMatch.frame.contains(header.frame),
                          "\(step): \(heading) is not on screen")
            backToMain(step)
        }

        if hasPrayerLog { checkPrayerLog(app) }

        // Hijri date toggles the callout in place; tapping again dismisses it.
        let hijri = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "AH")).firstMatch
        if hijri.waitForExistence(timeout: 3) {
            hijri.tap(); sleep(1); attach(app, "10 hijri callout"); hijri.tap(); sleep(1)
        }
        attach(app, "11 back on main")
    }

    /// Demo time is after Maghrib and before Isha, with nothing marked yet today.
    private func checkPrayerLog(_ app: XCUIApplication) {
        let mark = app.buttons["prayerLogMark"]
        XCTAssertTrue(mark.waitForExistence(timeout: 5), "prayer log: no mark button before anything is marked")
        XCTAssertEqual(mark.label, "Mark Maghrib completed")
        mark.tap()
        sleep(1)

        let maghrib = app.buttons["prayerLogCheck_maghrib"]
        XCTAssertTrue(maghrib.waitForExistence(timeout: 3), "prayer log: checklist did not appear")
        XCTAssertEqual(maghrib.value as? String, "Completed")
        XCTAssertFalse(mark.exists, "prayer log: mark button still showing")

        let fajr = app.buttons["prayerLogCheck_fajr"]
        fajr.tap()
        XCTAssertEqual(fajr.value as? String, "Completed")
        XCTAssertFalse(app.buttons["prayerLogCheck_isha"].isEnabled, "prayer log: Isha can be marked before its time")
        XCTAssertTrue(app.staticTexts["2 of 5 today"].exists, "prayer log: count did not update")
        sleep(1)

        app.buttons["prayerLogMore"].tap()
        let done = app.buttons["prayerLogHistoryDone"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "prayer log: history did not open")
        XCTAssertTrue(app.staticTexts["Today"].exists, "prayer log: history has no Today row")
        XCTAssertTrue(app.staticTexts["4 of 5"].exists, "prayer log: demo history days missing")
        sleep(2)
        done.tap()
        let closed = NSPredicate(format: "exists == false")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: closed, evaluatedWith: done)], timeout: 5), .completed,
                       "prayer log: history did not close")
        // The Method tile must keep its half of the row once the checklist shows.
        let method = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Method:'")).firstMatch
        let more = app.buttons["prayerLogMore"]
        XCTAssertLessThan(abs(method.frame.width - (more.frame.maxX - method.frame.maxX - 8) - 12), 30,
                          "prayer log: tiles in the row are not the same width")
    }

    /// Tapping the countdown switches it to time elapsed, and the choice survives a relaunch.
    func testCountdownToggle() {
        let app = XCUIApplication()
        func launch(_ lang: String) {
            app.launchArguments = ["-UITEST_DEMO", "-AppleLanguages", "(\(lang))"]
            app.launch()
            XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 20))
        }
        func countdown() -> XCUIElement { app.descendants(matching: .any)["countdownToggle"].firstMatch }
        launch("en")
        XCTAssertTrue(countdown().waitForExistence(timeout: 10), "countdown is not tappable")
        if countdown().label.contains("elapsed") { countdown().tap(); sleep(1) }
        XCTAssertTrue(countdown().label.contains("left"), countdown().label)
        attach(app, "countdown left")
        countdown().tap()
        sleep(1)
        XCTAssertTrue(countdown().label.contains("elapsed"), countdown().label)
        attach(app, "countdown elapsed")
        app.terminate()
        launch("en")
        XCTAssertTrue(countdown().waitForExistence(timeout: 10))
        XCTAssertTrue(countdown().label.contains("elapsed"), "choice was not remembered: \(countdown().label)")
        for lang in ["ar", "fr"] {
            app.terminate()
            launch(lang)
            sleep(1)
            attach(app, "countdown elapsed \(lang)")
        }
        countdown().tap()
        app.terminate()
    }

    /// Settings > Fajr Athan: every recording can be chosen and heard, tapping the one that
    /// is playing stops it, the switch hides the list, and the choice survives a relaunch.
    func testFajrAthanSettings() {
        let app = XCUIApplication()
        func open(_ lang: String) {
            app.terminate()
            app.launchArguments = ["-UITEST_DEMO", "-AppleLanguages", "(\(lang))"]
            app.launch()
            XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 20))
            app.buttons["settingsButton"].tap()
            let row = app.buttons["fajr-athan-row"]
            for _ in 0..<8 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(row.isHittable, "\(lang): no Fajr Athan row in Settings")
            attach(app, "fajr row \(lang)")
            row.tap()
            XCTAssertTrue(app.buttons["fajr-athan-match"].waitForExistence(timeout: 5))
            sleep(1)
        }
        func option(_ id: String) -> XCUIElement { app.buttons["fajr-athan-" + id] }
        func reveal(_ id: String) {
            for _ in 0..<6 where !option(id).isHittable { app.swipeUp(velocity: .slow) }
        }
        let ids = ["makkah", "madina", "quba", "calm", "newark", "texas", "malmo", "turkiye", "indonesia"]

        open("en")
        XCTAssertTrue(option("match").isSelected, "Match should be the default")
        // The default sound, Al-Aqsa, has no close recording: the row says so and plays nothing.
        XCTAssertTrue(option("match").label.contains("No close Fajr recording"), option("match").label)
        option("match").tap()
        sleep(1)
        XCTAssertTrue(option("match").isSelected)
        XCTAssertFalse(option("match").label.contains("Stop"), "Match should not play for Al-Aqsa")
        attach(app, "fajr page en")
        for id in ids {
            reveal(id)
            option(id).tap()
            print("FAJRTAP \(id) \(Date().timeIntervalSince1970)")
            // Longer when recording a demo of the recordings.
            sleep(UInt32(ProcessInfo.processInfo.environment["FAJR_DWELL"] ?? "") ?? 2)
            XCTAssertTrue(option(id).isSelected, "\(id) was not selected")
            XCTAssertTrue(option(id).images["Stop"].exists || option(id).label.contains("Stop"), "\(id) is not playing: \(option(id).label)")
        }
        attach(app, "fajr page en bottom")
        option("indonesia").tap()
        print("FAJRTAP stop \(Date().timeIntervalSince1970)")
        sleep(1)
        XCTAssertFalse(option("indonesia").label.contains("Stop"), "second tap did not stop it")
        XCTAssertTrue(option("indonesia").isSelected)
        app.buttons.matching(NSPredicate(format: "label == 'Done'")).firstMatch.tap()
        sleep(1)
        attach(app, "fajr row chosen")
        app.terminate()

        for lang in ["ar", "de", "ru", "zh-Hans"] {
            open(lang)
            attach(app, "fajr page \(lang)")
            app.swipeUp()
            attach(app, "fajr page \(lang) bottom")
        }

        open("en")
        for _ in 0..<4 where !app.switches["fajr-athan-toggle"].isHittable { app.swipeDown() }
        app.switches["fajr-athan-toggle"].switches.firstMatch.tap()
        sleep(1)
        XCTAssertFalse(option("match").exists, "turning it off should hide the recordings")
        attach(app, "fajr page off")
        app.terminate()
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
