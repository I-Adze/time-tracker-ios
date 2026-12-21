//
//  StopSessionIntent+Widget.swift
//  FocusTrackerWidget
//

extension StopSessionIntent {
    /// Never called: the system runs this intent in the app, which has the real implementation.
    /// The widget extension can't see sessions, so this only lets the intent compile here.
    @MainActor
    func stopSession() async {}
}
