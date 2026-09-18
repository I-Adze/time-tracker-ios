//
//  DurationFormat.swift
//  Focus
//
//  Human-readable durations. Minutes are zero-padded once hours are shown so
//  values stay legible and never overflow (e.g. 50m, 2h 11m, 128h 12m).
//

import Foundation

enum DurationFormat {
    static func short(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        return hours > 0 ? "\(hours)h \(String(format: "%02d", minutes))m" : "\(minutes)m"
    }

    /// Uppercased variant for day-group headers, e.g. "3H 01M".
    static func shortUpper(_ seconds: TimeInterval) -> String {
        short(seconds).uppercased()
    }

    /// Running-clock style for the live timer, e.g. "05:09" or "1:05:09".
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%02d:%02d", minutes, secs)
    }
}
