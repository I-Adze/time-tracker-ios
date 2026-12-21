//
//  SessionTimer.swift
//  Focus
//
//  Stopping a session, shared by the Timer screen and the Live Activity's Stop button.
//

import ActivityKit
import Foundation
import SwiftData

@MainActor
enum SessionTimer {
    /// Saves the running session with its final duration and ends the timer.
    ///
    /// Saves straight away rather than waiting for autosave, because the Live Activity can call
    /// this while the app is in the background and about to be suspended again.
    static func stop(in context: ModelContext, at now: Date = Date()) {
        let timers = (try? context.fetch(FetchDescriptor<TimerState>())) ?? []
        for timer in timers {
            if let session = timer.session {
                session.duration = now.timeIntervalSince(session.startDate)
                context.insert(session)
            }
            context.delete(timer)
        }
        do {
            try context.save()
        } catch {
            print("[SessionTimer] failed to save the stopped session: \(error)")
        }
    }

    static func endLiveActivities() async {
        for activity in Activity<FocusActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

extension StopSessionIntent {
    /// Runs in the app's process: the system never runs a LiveActivityIntent in the widget.
    @MainActor
    func stopSession() async {
        SessionTimer.stop(in: AppStore.container.mainContext)
        await SessionTimer.endLiveActivities()
    }
}
