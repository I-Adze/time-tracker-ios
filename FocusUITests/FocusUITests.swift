//
//  FocusUITests.swift
//  FocusUITests
//
//  End-to-end tests of the main flows. Each launches the real app against a
//  throwaway store (see Focus/Debug/UITestEnvironment.swift).
//

import XCTest

@MainActor
final class FocusUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    // MARK: Timer

    func testStartAndFinishSession() throws {
        launch("-uiTestingSeedTags")

        tap(app.buttons["tagChip.Work"])
        tap(app.buttons["Start Work"])

        let stop = app.buttons["Stop & save"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5), "The timer should be running")
        let clock = app.staticTexts["timerClock"]
        let ticking = expectation(for: NSPredicate(format: "label != '00:00'"), evaluatedWith: clock)
        wait(for: [ticking], timeout: 5)
        XCTAssertFalse(row("Work").isEnabled, "A running session can't be opened")

        stop.tap()

        XCTAssertTrue(app.buttons["Start Work"].waitForExistence(timeout: 5), "The timer should have stopped")
        XCTAssertEqual(clock.label, "00:00")
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(row("Work").isEnabled, "The finished session can be opened")

        relaunch()
        XCTAssertTrue(row("Work").waitForExistence(timeout: 5), "The finished session should be saved")
        XCTAssertFalse(stop.exists, "The timer should still be stopped")
    }

    // MARK: Tags

    func testCreateTagAndUseIt() throws {
        launch()
        XCTAssertFalse(app.buttons["Start"].isEnabled, "Nothing to start without a tag")

        tap(app.buttons["newTag"])
        type("Reading", into: app.textFields["Name"])
        tap(app.descendants(matching: .any)["green"].firstMatch)
        tap(app.buttons["Add"])

        // A new tag is selected straight away.
        tap(app.buttons["Start Reading"])
        tap(app.buttons["Stop & save"])
        XCTAssertTrue(row("Reading").waitForExistence(timeout: 5), "The session should use the new tag")

        relaunch()
        XCTAssertTrue(app.buttons["tagChip.Reading"].waitForExistence(timeout: 5), "The tag should be saved")
        XCTAssertTrue(row("Reading").exists)
    }

    // MARK: Sessions

    func testAddPastSession() throws {
        try skipJustAfterMidnight()
        launch("-uiTestingSeedTags")

        tap(app.buttons["Add a past session"])
        XCTAssertTrue(app.navigationBars["Add session"].waitForExistence(timeout: 5))
        tap(formChip("Study"))
        type("Chapter 4", into: noteField)
        tap(app.buttons["Save"])

        // The form starts on the hour ending now.
        XCTAssertTrue(row("Study", "1h 00m").waitForExistence(timeout: 5))

        relaunch()
        tap(row("Study", "1h 00m"))
        XCTAssertTrue(noteField.waitForExistence(timeout: 5))
        XCTAssertEqual(noteField.value as? String, "Chapter 4")
    }

    func testEditSession() throws {
        try skipJustAfterMidnight()
        launch("-uiTestingSeedSession")

        tap(row("Work", "00:00 – 00:45", "45m"))
        tap(formChip("Study"))
        changeEnd(from: "00:45", toMinutes: "30")
        // Tap the end of the first line, so typing adds to the existing note.
        noteField.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.15)).tap()
        noteField.typeText(" the week")
        tap(app.buttons["Save"])

        XCTAssertTrue(row("Study", "00:00 – 00:30", "30m").waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 1, "Editing shouldn't add a second session")

        relaunch()
        tap(row("Study", "00:00 – 00:30", "30m"))
        XCTAssertTrue(noteField.waitForExistence(timeout: 5))
        XCTAssertEqual(noteField.value as? String, "Planning the week")
    }

    func testDeleteFromSessionDetail() throws {
        try skipJustAfterMidnight()
        launch("-uiTestingSeedSession")

        tap(row("Work"))
        tap(app.buttons["Delete session"])
        try confirmDelete()

        XCTAssertTrue(row("Work").waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add a past session"].isHittable, "The sheet should have closed")

        relaunch()
        XCTAssertTrue(app.buttons["Add a past session"].waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 0, "The session should stay deleted")
    }

    func testSwipeToDeleteInAllSessions() throws {
        try skipJustAfterMidnight()
        launch("-uiTestingSeedSession")

        tap(app.tabBars.buttons["Stats"])
        tap(app.buttons["See all"])
        XCTAssertTrue(app.navigationBars["All sessions"].waitForExistence(timeout: 5))
        let session = row("Work")
        XCTAssertTrue(session.waitForExistence(timeout: 5))
        session.swipeLeft()
        tap(app.buttons["Delete"])
        try confirmDelete()

        XCTAssertTrue(app.staticTexts["No sessions yet"].waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 0)
    }

    // MARK: Launching

    private func launch(_ options: String...) {
        // A fixed locale keeps button names and picker wheels the same on every simulator.
        app.launchArguments = ["-uiTesting", "-AppleLocale", "en_GB", "-AppleLanguages", "(en-GB)"] + options
        app.launch()
    }

    /// Leaves the app the way a person would, then opens it again on the same data.
    private func relaunch() {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
        app.terminate()
        launch("-uiTestingKeepData")
    }

    /// The seeded and default times fall on today, which isn't true this early in the day.
    private func skipJustAfterMidnight() throws {
        try XCTSkipIf(Calendar.current.component(.hour, from: Date()) < 2, "Needs to run after 02:00")
    }

    // MARK: Elements

    private var rows: XCUIElementQuery { app.buttons.matching(identifier: "sessionRow") }

    /// The session row whose text includes all of the given parts.
    private func row(_ parts: String...) -> XCUIElement {
        rows.matching(NSCompoundPredicate(andPredicateWithSubpredicates: parts.map {
            NSPredicate(format: "label CONTAINS %@", $0)
        })).firstMatch
    }

    /// A tag chip in the session form. The Timer's own chips are still there behind the sheet.
    private func formChip(_ name: String) -> XCUIElement {
        app.collectionViews.buttons["tagChip.\(name)"]
    }

    /// A vertical TextField is exposed as a text view.
    private var noteField: XCUIElement {
        app.descendants(matching: .any)["note"].firstMatch
    }

    // MARK: Actions

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing \(element)", file: file, line: line)
        element.tap()
    }

    private func type(_ text: String, into field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        tap(field, file: file, line: line)
        field.typeText(text)
    }

    private func changeEnd(from time: String, toMinutes minutes: String) {
        tap(app.datePickers["ends"].buttons[time])
        let wheel = app.pickerWheels.element(boundBy: 1)
        XCTAssertTrue(wheel.waitForExistence(timeout: 5))
        wheel.adjust(toPickerWheelValue: minutes)
        // Tap outside to close the picker.
        app.navigationBars["Session"].staticTexts["Session"].tap()
        XCTAssertTrue(wheel.waitForNonExistence(timeout: 5))
    }

    /// The confirm's button has the same name as the one that opened it, so look for its message first.
    private func confirmDelete() throws {
        let message = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'removed from your stats'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5), "Deleting should ask first")
        let buttons = app.buttons.matching(identifier: "Delete session").allElementsBoundByIndex
        try XCTUnwrap(buttons.last { $0.isHittable }, "Missing the confirm button").tap()
    }
}
