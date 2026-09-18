//
//  FocusTrackerWidgetLiveActivity.swift
//  FocusTrackerWidget
//

import ActivityKit
import WidgetKit
import SwiftUI

// MARK: - Lap maths (derived from the session start at render time)

private struct Lap {
    let completedHours: Int
    let sweep: Double        // 0...1 through the current hour
    let hourStart: Date
    let hourEnd: Date
    let minuteInHour: Int
}

private func lap(from start: Date, now: Date = Date()) -> Lap {
    let elapsed = max(0, now.timeIntervalSince(start))
    let completed = Int(elapsed / 3600)
    let hourStart = start.addingTimeInterval(Double(completed) * 3600)
    let inHour = elapsed - Double(completed) * 3600
    return Lap(
        completedHours: completed,
        sweep: inHour / 3600,
        hourStart: hourStart,
        hourEnd: hourStart.addingTimeInterval(3600),
        minuteInHour: Int(inHour / 60)
    )
}

private func hoursMinutes(from start: Date, now: Date = Date()) -> String {
    let total = Int(max(0, now.timeIntervalSince(start)))
    return "\(total / 3600):\(String(format: "%02d", (total % 3600) / 60))"
}

private func hourOrdinal(_ completedHours: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .ordinal
    return formatter.string(from: NSNumber(value: completedHours + 1)) ?? "\(completedHours + 1)th"
}

private func statusLine(start: Date) -> String {
    let completed = lap(from: start).completedHours
    let time = start.formatted(date: .omitted, time: .shortened)
    return completed == 0 ? "Since \(time)" : "\(hourOrdinal(completed)) hour · since \(time)"
}

// MARK: - Reusable ring + pips

private struct LapRing: View {
    let start: Date
    let colour: Color
    var lineWidth: CGFloat = 7
    var bankedAlpha: Double = 0.30
    var core: Color = .clear
    var showPips: Bool = false

    var body: some View {
        let info = lap(from: start)
        ZStack {
            Circle().stroke(
                info.completedHours >= 1 ? colour.opacity(bankedAlpha) : Color.white.opacity(0.16),
                lineWidth: lineWidth
            )
            Circle()
                .trim(from: 0, to: info.sweep)
                .stroke(colour, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if core != .clear {
                Circle().fill(core).padding(lineWidth + 1)
            }
            if showPips, info.completedHours >= 1 {
                PipRow(count: info.completedHours, colour: colour)
            }
        }
    }
}

private struct PipRow: View {
    let count: Int
    let colour: Color

    var body: some View {
        HStack(spacing: 3) {
            if count <= 5 {
                ForEach(0..<count, id: \.self) { _ in
                    Circle().fill(colour).frame(width: 4, height: 4)
                }
            } else {
                Text("5 +")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(colour)
            }
        }
    }
}

// MARK: - Widget

struct FocusTrackerWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            lockScreen(context)
                .padding(16)
                .activityBackgroundTint(Color(red: 38 / 255, green: 40 / 255, blue: 46 / 255))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let colour = colourFor(context.attributes.tagColour)
            let start = context.state.startDate
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LapRing(start: start, colour: colour, lineWidth: 6, core: .black, showPips: true)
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
                    Text(timerInterval: start...start.addingTimeInterval(86_400), countsDown: false)
                        .font(.system(size: 26, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(width: 96)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    stopButton(full: true)
                }
            } compactLeading: {
                LapRing(start: start, colour: colour, lineWidth: 3, core: .black)
                    .frame(width: 18, height: 18)
            } compactTrailing: {
                Text(hoursMinutes(from: start))
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            } minimal: {
                LapRing(start: start, colour: colour, lineWidth: 3, core: .black)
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
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.accentColor)
                    .frame(width: 16, height: 16)
                Text("TIME TRACKER")
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(0.3)
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text(start, style: .time)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.45))
            }

            HStack(spacing: 16) {
                LapRing(start: start, colour: colour, lineWidth: 7,
                        core: Color(red: 38 / 255, green: 42 / 255, blue: 49 / 255), showPips: true)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.tagName)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.white)
                    Text(statusLine(start: start))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Text(timerInterval: start...start.addingTimeInterval(86_400), countsDown: false)
                    .font(.system(size: 30, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }

            HStack(spacing: 12) {
                let info = lap(from: start)
                ProgressView(timerInterval: info.hourStart...info.hourEnd, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .tint(colour)
                Text("\(String(format: "%02d", info.minuteInHour)) / 60m")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.5))
                stopButton(full: false)
            }
        }
    }

    // MARK: Stop control (styled; interactive in a later step)

    private func stopButton(full: Bool) -> some View {
        Text(full ? "Stop & save" : "Stop")
            .font(.system(size: full ? 15 : 14, weight: .semibold))
            .foregroundStyle(Color(red: 1, green: 0.42, blue: 0.52))
            .frame(maxWidth: full ? .infinity : nil)
            .padding(.vertical, full ? 13 : 8)
            .padding(.horizontal, full ? 0 : 16)
            .background(
                Group {
                    if full {
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color(red: 1, green: 0.21, blue: 0.37).opacity(0.2))
                    } else {
                        Capsule().fill(Color(red: 1, green: 0.21, blue: 0.37).opacity(0.22))
                    }
                }
            )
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
