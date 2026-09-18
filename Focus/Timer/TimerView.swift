//
//  TimerView.swift
//  Focus
//

import ActivityKit
import SwiftData
import SwiftUI

struct TimerView: View {
    @Environment(\.modelContext) private var context
    @Query private var allTimers: [TimerState]
    @Query(sort: \Session.startDate, order: .reverse) private var allSessions: [Session]
    @Query private var tags: [Tag]

    @AppStorage("selectedTagID") private var selectedTagID: UUID?
    @State private var showAddTag = false

    var onOpenStats: () -> Void = {}

    private var timerState: TimerState? { allTimers.first }
    private var isRunning: Bool { timerState != nil }

    private var selectedTag: Tag? {
        tags.first(where: { $0.uuid == selectedTagID })
    }

    private var todaySessions: [Session] {
        allSessions.filter { Calendar.current.isDateInToday($0.startDate) }
    }

    private var todayTotal: TimeInterval {
        todaySessions.reduce(0) { $0 + $1.duration }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                tagChips
                timerCircle
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                actions
                if !todaySessions.isEmpty {
                    earlierToday
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .sheet(isPresented: $showAddTag) {
            AddTagSheet { tag in
                context.insert(tag)
                selectedTagID = tag.uuid
                showAddTag = false
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Text("Timer")
                .font(.system(size: 30, weight: .bold))
                .tracking(-0.5)
            Spacer()
            Button(action: onOpenStats) {
                HStack(spacing: 6) {
                    Text("TODAY")
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(0.4)
                        .foregroundStyle(.secondary)
                    Text(DurationFormat.short(todayTotal))
                        .font(.system(size: 15, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color(.secondarySystemGroupedBackground)))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Tag chips

    private var tagChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tags) { tag in
                    TagChip(tag: tag, isSelected: tag.uuid == selectedTagID) {
                        selectedTagID = tag.uuid
                    }
                }
                Button {
                    showAddTag = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("New")
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .overlay(
                        Capsule().strokeBorder(
                            style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])
                        )
                        .foregroundStyle(Color(.tertiaryLabel))
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 1)
        }
        .disabled(isRunning)
        .opacity(isRunning ? 0.5 : 1)
    }

    // MARK: Timer circle

    private var timerCircle: some View {
        Group {
            if let start = timerState?.session?.startDate {
                TimelineView(.periodic(from: start, by: 1)) { context in
                    ringView(elapsed: context.date.timeIntervalSince(start), start: start)
                }
            } else {
                ringView(elapsed: nil, start: nil)
            }
        }
        .frame(width: 244, height: 244)
    }

    private func ringView(elapsed: TimeInterval?, start: Date?) -> some View {
        let tag = timerState?.session?.tag ?? selectedTag
        let colour = tag.map { colourFor($0.colour) } ?? Color(.systemGray3)
        let completedHours = elapsed.map { Int($0 / 3600) } ?? 0
        let fraction = elapsed.map { ($0 - Double(completedHours) * 3600) / 3600 } ?? 0
        // Once an hour is banked the whole track tints, so it never looks emptier
        // than a moment ago; the arc then shows only the current hour's progress.
        let track: Color = completedHours >= 1 ? colour.opacity(0.22) : Color(.systemGray5)
        // Shrink the digits once the hours field appears so the longer string fits.
        let digitsSize: CGFloat = (elapsed ?? 0) >= 3600 ? 38 : 46

        return ZStack {
            Circle().fill(Color(.secondarySystemGroupedBackground))
            Circle().strokeBorder(track, lineWidth: 18)
            if elapsed != nil {
                Circle()
                    .inset(by: 9)
                    .trim(from: 0, to: fraction)
                    .stroke(colour, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Circle().fill(colour).frame(width: 9, height: 9)
                    Text(tag?.name ?? "No tag")
                        .font(.system(size: 17, weight: .semibold))
                }
                Text(elapsed.map(DurationFormat.clock) ?? "00:00")
                    .font(.system(size: digitsSize, weight: .bold))
                    .monospacedDigit()
                if completedHours >= 1 {
                    PipsView(count: completedHours, colour: colour)
                }
                Text(subtitle(elapsed: elapsed, start: start))
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(34)
        }
    }

    private func subtitle(elapsed: TimeInterval?, start: Date?) -> String {
        guard let elapsed, let start else { return "Tap start to begin" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let since = formatter.string(from: start)
        let completedHours = Int(elapsed / 3600)
        return completedHours == 0
            ? "Since \(since)"
            : "\(ordinal(completedHours + 1)) hour · since \(since)"
    }

    private func ordinal(_ n: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return formatter.string(from: NSNumber(value: n)) ?? "\(n)th"
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: 10) {
            if isRunning {
                Button(action: stop) {
                    Text("Stop & save")
                        .filledLabel(background: .red)
                }
            } else {
                Button(action: start) {
                    Text(selectedTag.map { "Start \($0.name)" } ?? "Start")
                        .filledLabel(background: .accentColor)
                }
                .disabled(selectedTag == nil)
                Button {
                    // TODO: add a past session (manual add)
                } label: {
                    Text("Add a past session")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemFill)))
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: Earlier today

    private var earlierToday: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("EARLIER TODAY")
                .font(.system(size: 13, weight: .semibold))
                .tracking(0.4)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .padding(.top, 6)
            VStack(spacing: 0) {
                ForEach(Array(todaySessions.enumerated()), id: \.element.persistentModelID) { index, session in
                    if index > 0 { Divider() }
                    SessionRow(session: session)
                }
            }
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
        }
    }

    // MARK: Timer control

    private func start() {
        guard let tag = selectedTag else { return }
        let startDate = Date()
        context.insert(TimerState(session: Session(startDate: startDate, tag: tag)))
        startLiveActivity(tag: tag, startDate: startDate)
    }

    private func stop() {
        if let session = timerState?.session {
            session.duration = Date().timeIntervalSince(session.startDate)
            context.insert(session)
        }
        if let ts = timerState {
            context.delete(ts)
        }
        endLiveActivities()
    }

    private func startLiveActivity(tag: Tag, startDate: Date) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = FocusActivityAttributes(tagName: tag.name, tagColour: tag.colour)
        let state = FocusActivityAttributes.ContentState(startDate: startDate)
        do {
            _ = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil)
            )
        } catch {
            print("[LiveActivity] failed to start: \(error)")
        }
    }

    private func endLiveActivities() {
        for activity in Activity<FocusActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}

// MARK: - Tag chip

private struct TagChip: View {
    let tag: Tag
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Circle()
                    .fill(colourFor(tag.colour))
                    .frame(width: 8, height: 8)
                Text(tag.name)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                Capsule().fill(isSelected
                    ? Color(.secondarySystemGroupedBackground)
                    : Color(.secondarySystemFill))
            )
            .overlay(
                Capsule().strokeBorder(colourFor(tag.colour), lineWidth: isSelected ? 2 : 0)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct PipsView: View {
    let count: Int
    let colour: Color

    var body: some View {
        HStack(spacing: 4) {
            if count <= 5 {
                ForEach(0..<count, id: \.self) { _ in
                    Circle().fill(colour).frame(width: 4, height: 4)
                }
            } else {
                ForEach(0..<5, id: \.self) { _ in
                    Circle().fill(colour).frame(width: 4, height: 4)
                }
                Text("+")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(colour)
            }
        }
        .frame(height: 6)
    }
}

private extension View {
    func filledLabel(background: Color) -> some View {
        self
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(RoundedRectangle(cornerRadius: 16).fill(background))
    }
}

#Preview {
    TimerView().modelContainer(previewContainer)
}
