//
//  FocusTrackerWidgetLiveActivity.swift
//  FocusTrackerWidget
//

import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI

// A Live Activity's views only run when the activity starts or is updated, and the app can't
// send updates while it's suspended. So anything that changes over time has to be a view the
// system animates by itself; don't calculate it from the current time.

// MARK: - Lap ring

/// A ring that fills over the first four hours, one quarter per hour, without needing updates.
///
/// It's the system's self-filling ring, with gaps cut at each hour mark. After four hours it
/// stays full while the clock keeps counting.
private struct LapRing: View {
    let start: Date
    let colour: Color
    /// The width of the gaps between hours, in points.
    var gap: CGFloat = 3

    private static let hourLength: TimeInterval = 3600

    var body: some View {
        ProgressView(timerInterval: start...start.addingTimeInterval(4 * Self.hourLength), countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.circular)
        .tint(colour)
        .mask(HourGaps(width: gap).fill(style: FillStyle(eoFill: true)))
    }
}

/// A square with a cross cut out of it, leaving gaps at 12, 3, 6 and 9 o'clock on a ring.
private struct HourGaps: Shape {
    let width: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addRect(CGRect(x: rect.midX - width / 2, y: rect.minY, width: width, height: rect.height))
        path.addRect(CGRect(x: rect.minX, y: rect.midY - width / 2, width: rect.width, height: width))
        return path
    }
}

// MARK: - Text

private struct ElapsedClock: View {
    let start: Date

    var body: some View {
        Text(timerInterval: start...start.addingTimeInterval(86_400), countsDown: false)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.white)
    }
}

private func statusLine(start: Date) -> String {
    "Since \(start.formatted(date: .omitted, time: .shortened))"
}

private let lockScreenBackground = Color(red: 38 / 255, green: 40 / 255, blue: 46 / 255)

// MARK: - Widget

struct FocusTrackerWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            lockScreen(context)
                .padding(16)
                .activityBackgroundTint(lockScreenBackground)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let colour = colourFor(context.attributes.tagColour)
            let start = context.state.startDate
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LapRing(start: start, colour: colour)
                        .frame(width: 52, height: 52)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(context.attributes.tagName)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                        Text(statusLine(start: start))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ElapsedClock(start: start)
                        .font(.system(size: 26, weight: .bold))
                        .frame(width: 96)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    stopButton
                }
            } compactLeading: {
                LapRing(start: start, colour: colour, gap: 2)
                    .frame(width: 18, height: 18)
            } compactTrailing: {
                // Wide enough for h:mm:ss, which this clock shows after the first hour.
                ElapsedClock(start: start)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 64)
            } minimal: {
                LapRing(start: start, colour: colour, gap: 2)
                    .frame(width: 19, height: 19)
            }
        }
    }

    // MARK: Lock screen

    @ViewBuilder
    private func lockScreen(_ context: ActivityViewContext<FocusActivityAttributes>) -> some View {
        let colour = colourFor(context.attributes.tagColour)
        let start = context.state.startDate
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                LapRing(start: start, colour: colour)
                    .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.tagName)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.white)
                    Text(statusLine(start: start))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                ElapsedClock(start: start)
                    .font(.system(size: 30, weight: .bold))
            }
            stopButton
        }
    }

    // MARK: Stop control

    /// Stops and saves the session in the background, without opening the app.
    private var stopButton: some View {
        Button(intent: StopSessionIntent()) {
            Text("Stop & save")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(red: 1, green: 0.42, blue: 0.52))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color(red: 1, green: 0.21, blue: 0.37).opacity(0.2))
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Preview

extension FocusActivityAttributes {
    fileprivate static var preview: FocusActivityAttributes {
        FocusActivityAttributes(tagName: "Work", tagColour: "blue")
    }
}

extension FocusActivityAttributes.ContentState {
    fileprivate static var sample: FocusActivityAttributes.ContentState {
        FocusActivityAttributes.ContentState(startDate: Date().addingTimeInterval(-4_062))
    }
}

#Preview("Notification", as: .content, using: FocusActivityAttributes.preview) {
    FocusTrackerWidgetLiveActivity()
} contentStates: {
    FocusActivityAttributes.ContentState.sample
}
