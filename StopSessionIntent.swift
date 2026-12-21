//
//  StopSessionIntent.swift
//  Focus
//
//  Compiled into both the app and the widget extension. The widget needs the type for the
//  Live Activity's Stop button, but because this is a LiveActivityIntent the system always runs
//  `perform()` in the app's process, even when the app is closed. `stopSession()` is therefore
//  implemented in each target: for real in the app (SessionTimer.swift), and as an unused
//  placeholder in the widget (StopSessionIntent+Widget.swift).
//

import AppIntents

struct StopSessionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop session"
    static let description = IntentDescription("Stops the running timer and saves the session.")
    // Only offered on the Live Activity for now, not in Shortcuts or Siri.
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await stopSession()
        return .result()
    }
}
