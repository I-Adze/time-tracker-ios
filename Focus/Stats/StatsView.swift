//
//  StatsView.swift
//  Focus
//
//  Redesigned Stats screen: period summary donut, category breakdown, and a
//  list that reshapes per granularity (sessions / busiest days / by month).
//

import SwiftData
import SwiftUI

public struct StatsView: View {
    @Query private var sessions: [Session]
    @AppStorage("statsPeriod") private var period: StatsPeriod = .week
    @State private var offset: Int = 0
    @State private var showExport = false
    @State private var addRequest: AddRequest?
    @State private var showAllSessions = false

    public var body: some View {
        NavigationStack {
            content
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: $showAllSessions) { AllSessionsView() }
        }
    }

    private var content: some View {
        let summary = computeStats(sessions: sessions, period: period, offset: offset)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                PeriodPicker(period: $period)
                PeriodNavigator(period: period, offset: $offset)

                VStack(alignment: .leading, spacing: 14) {
                    if summary.total > 0 {
                        SummaryCard(summary: summary, period: period)
                        BreakdownCard(categories: summary.categories)

                        HStack(alignment: .firstTextBaseline) {
                            Text(summary.listTitle)
                                .font(.system(size: 20, weight: .bold))
                            Spacer()
                            Button("See all") { showAllSessions = true }
                                .font(.system(size: 17))
                        }
                        .padding(.horizontal, 4)
                        .padding(.top, 8)

                        listView(summary.list)
                    } else {
                        EmptyStateView(
                            isCurrentPeriod: offset == 0,
                            jump: nearestTracked(sessions: sessions, period: period, offset: offset),
                            onJump: { target in
                                withAnimation(.easeInOut(duration: 0.2)) { offset = target }
                            },
                            onAdd: { addRequest = AddRequest(day: lastDayToAdd) }
                        )
                    }
                }
                .id(offset)
                .transition(.opacity)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .sheet(isPresented: $showExport) {
            NavigationStack { ExportView(showsCloseButton: true) }
        }
        .sheet(item: $addRequest) { AddSessionSheet(day: $0.day) }
        .animation(.easeInOut(duration: 0.2), value: offset)
        .onChange(of: period) { _, _ in offset = 0 }
        .simultaneousGesture(
            DragGesture(minimumDistance: 20).onEnded { value in
                let dx = value.translation.width, dy = value.translation.height
                guard abs(dx) > 60, abs(dx) > abs(dy) * 1.5 else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    if dx < 0 {
                        if offset > 0 { offset -= 1 }              // swipe left → newer
                    } else {
                        offset += 1                                 // swipe right → older (always allowed)
                    }
                }
            }
        )
    }

    /// The current period adds the hour ending now; a past period pre-fills its last day.
    private var lastDayToAdd: Date? {
        guard offset > 0 else { return nil }
        let range = period.range(offset: offset)
        return Calendar.current.date(byAdding: .day, value: -1, to: range.end)
    }

    private struct AddRequest: Identifiable {
        let id = UUID()
        let day: Date?
    }

    @ViewBuilder
    private func listView(_ list: StatsList) -> some View {
        switch list {
        case .sessions(let groups):
            SessionGroupsView(groups: groups)
        case .aggregate(let header, let rows):
            AggregateListView(header: header, rows: rows)
        }
    }

    private var header: some View {
        HStack {
            Text("Stats")
                .font(.system(size: 30, weight: .bold))
                .tracking(-0.5)
            Spacer()
            Button {
                showExport = true
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color(.secondarySystemGroupedBackground)))
            }
        }
    }
}

// MARK: - Period picker (pill style)

struct PeriodPicker: View {
    @Binding var period: StatsPeriod

    var body: some View {
        HStack(spacing: 4) {
            ForEach(StatsPeriod.allCases) { option in
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { period = option }
                } label: {
                    Text(option.rawValue)
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundStyle(period == option ? Color.white : Color.secondary)
                        .background {
                            if period == option {
                                Capsule().fill(Color.accentColor)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Color(.tertiarySystemFill)))
    }
}

// MARK: - Period navigator

struct PeriodNavigator: View {
    let period: StatsPeriod
    @Binding var offset: Int

    var body: some View {
        HStack(spacing: 8) {
            arrow("chevron.left", enabled: offset > 0, label: "Newer \(period.rawValue.lowercased())") {
                offset -= 1
            }
            VStack(spacing: 1) {
                Text(period.navigatorPrimary(offset: offset))
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(period.navigatorSecondary(offset: offset))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            arrow("chevron.right", enabled: true, label: "Older \(period.rawValue.lowercased())") {
                offset += 1
            }
        }
    }

    private func arrow(_ systemName: String, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { action() }
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(enabled ? Color.accentColor : Color(.tertiaryLabel))
                .frame(width: 34, height: 34)
                .background(
                    Circle().fill(enabled ? Color(.secondarySystemGroupedBackground) : Color(.quaternarySystemFill))
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

// MARK: - Summary card

struct SummaryCard: View {
    let summary: StatsSummary
    let period: StatsPeriod

    var body: some View {
        HStack(spacing: 20) {
            DonutView(
                categories: summary.categories,
                centerCaption: "TRACKED",
                centerValue: DurationFormat.short(summary.total)
            )
            VStack(alignment: .leading, spacing: 12) {
                Text(summary.coverageLabel)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(secondaryLabel)
                    .font(.system(size: 15, weight: .medium))
                if let delta = summary.deltaPercent {
                    DeltaRow(percent: delta)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
    }

    private var secondaryLabel: String {
        switch period {
        case .day:
            return "\(summary.sessionCount) session\(summary.sessionCount == 1 ? "" : "s")"
        case .week, .month, .year:
            return "\(DurationFormat.short(summary.avgPerDay)) avg / day"
        }
    }
}

struct DeltaRow: View {
    let percent: Double

    var body: some View {
        let isUp = percent >= 0
        let colour: Color = isUp ? .green : .red
        HStack(spacing: 6) {
            Image(systemName: isUp ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                .font(.system(size: 9))
                .foregroundStyle(colour)
            Text("\(abs(Int(percent.rounded())))%")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(colour)
            Text("vs previous")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Category breakdown

struct BreakdownCard: View {
    let categories: [CategoryStat]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(categories) { category in
                Divider()
                CategoryRow(category: category)
            }
            Divider()
            Text("Manage categories")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 14)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
    }
}

struct CategoryRow: View {
    let category: CategoryStat

    private var colour: Color {
        category.tag.map { colourFor($0.colour) } ?? Color(.systemGray3)
    }

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(colour)
                    .frame(width: 10, height: 10)
                Text(category.name)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(DurationFormat.short(category.seconds))
                    .font(.system(size: 16, weight: .semibold))
                    .monospacedDigit()
                Text("\(category.percent)%")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .frame(width: 38, alignment: .trailing)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.tertiarySystemFill))
                    Capsule().fill(colour)
                        .frame(width: geo.size.width * CGFloat(category.percent) / 100)
                }
            }
            .frame(height: 6)
        }
        .padding(.vertical, 14)
    }
}

// MARK: - Session groups (Day / Week)

struct SessionGroupsView: View {
    let groups: [DaySessions]
    @State private var editing: Session?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(groups) { group in
                Text(dayHeaderLabel(group.day, total: group.total))
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .padding(.top, 10)

                VStack(spacing: 0) {
                    ForEach(Array(group.sessions.enumerated()), id: \.element.persistentModelID) { index, session in
                        if index > 0 { Divider() }
                        Button { editing = session } label: { SessionRow(session: session) }
                            .buttonStyle(.plain)
                            .disabled(session.timerState != nil)
                    }
                }
                .padding(.horizontal, 16)
                .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
            }
        }
        .sheet(item: $editing) { SessionDetailSheet(session: $0) }
    }
}

struct SessionRow: View {
    let session: Session

    private var colour: Color {
        session.tag.map { colourFor($0.colour) } ?? Color(.systemGray3)
    }

    var body: some View {
        HStack(spacing: 12) {
            iconTile(colour: colour)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.tag?.name ?? "No Tag")
                    .font(.system(size: 16, weight: .semibold))
                Text(timeRange)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(DurationFormat.short(session.duration))
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
            // The running session can't be opened, so it gets no chevron.
            if session.timerState == nil { chevron }
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }

    private var timeRange: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let end = session.startDate.addingTimeInterval(session.duration)
        return "\(formatter.string(from: session.startDate)) – \(formatter.string(from: end))"
    }
}

// MARK: - Aggregate list (Month / Year)

struct AggregateListView: View {
    let header: String
    let rows: [AggregateRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(header)
                .font(.system(size: 13, weight: .semibold))
                .tracking(0.4)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .padding(.top, 10)

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { Divider() }
                    AggregateRowView(row: row)
                }
            }
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
        }
    }
}

struct AggregateRowView: View {
    let row: AggregateRow

    var body: some View {
        HStack(spacing: 12) {
            iconTile(colour: row.colour)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title)
                    .font(.system(size: 16, weight: .semibold))
                Text(row.meta)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(DurationFormat.short(row.total))
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
            chevron
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}

// MARK: - Shared row bits

func iconTile(colour: Color) -> some View {
    RoundedRectangle(cornerRadius: 10)
        .fill(colour.opacity(0.12))
        .frame(width: 34, height: 34)
        .overlay {
            Image(systemName: "tag.fill")
                .font(.system(size: 14))
                .foregroundStyle(colour)
        }
}

var chevron: some View {
    Image(systemName: "chevron.right")
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Color(.tertiaryLabel))
}

// MARK: - Empty state (period with no tracked sessions)

struct EmptyStateView: View {
    let isCurrentPeriod: Bool
    let jump: JumpTarget?
    let onJump: (Int) -> Void
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            emptyCard
            if let jump { jumpRow(jump) }
            reassurance
        }
    }

    private var title: String {
        isCurrentPeriod ? "Nothing tracked yet" : "Nothing tracked"
    }

    private var message: String {
        isCurrentPeriod
            ? "Start the timer to begin tracking — sessions will appear here."
            : "No sessions were tracked in this period."
    }

    private var emptyCard: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .strokeBorder(style: StrokeStyle(lineWidth: 12, dash: [6, 6]))
                    .foregroundStyle(Color(.systemGray4).opacity(0.6))
                    .frame(width: 116, height: 116)
                Text("0h")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Color(.tertiaryLabel))
            }
            .padding(.bottom, 12)

            Text(title)
                .font(.system(size: 20, weight: .bold))
                .multilineTextAlignment(.center)
            Text(message)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 250)

            VStack(spacing: 10) {
                if isCurrentPeriod {
                    // The current period can be filled by tracking now.
                    filledButton("Start timer") { /* TODO: start timer (needs tab switch) */ }
                    tintedButton("Add a past session", action: onAdd)
                } else {
                    // A past period can only be filled by adding a session by hand.
                    filledButton("Add a past session", action: onAdd)
                }
            }
            .padding(.top, 18)
        }
        .padding(EdgeInsets(top: 34, leading: 24, bottom: 26, trailing: 24))
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
    }

    private func filledButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.accentColor))
        }
        .buttonStyle(.plain)
    }

    private func tintedButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
    }

    private func jumpRow(_ jump: JumpTarget) -> some View {
        Button {
            onJump(jump.offset)
        } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 34, height: 34)
                    .overlay {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.accentColor)
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(jump.label)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(jump.meta)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                chevron
            }
            .padding(.vertical, 15)
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
        }
        .buttonStyle(.plain)
    }

    private var reassurance: some View {
        Text("Streaks and averages ignore untracked periods, so a gap won’t skew your stats.")
            .font(.system(size: 13))
            .foregroundStyle(Color(.tertiaryLabel))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 6)
    }
}

#Preview {
    StatsView().modelContainer(previewContainer)
}
