//
//  ExportPickers.swift
//  Focus
//
//  The two sheets pushed from the Export CSV screen. Each one's subhead carries
//  a live session count, so the cost of a choice is visible while making it.
//

import SwiftUI

// MARK: - Shared chrome

struct ExportCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
    }
}

private struct PickerSheet<Content: View>: View {
    let title: String
    let subhead: String
    @ViewBuilder var content: Content

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(title)
                        .font(.system(size: 22, weight: .bold))
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.system(size: 17, weight: .semibold))
                }
                .padding(.horizontal, 4)

                Text(subhead)
                    .font(.system(size: 14, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .padding(.top, -8)

                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .background(Color(.systemGroupedBackground))
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Categories

struct CategoriesPickerSheet: View {
    let stats: [ExportCategoryStat]
    @Binding var selection: Set<UUID>

    private var active: [ExportCategoryStat] { stats.filter { !$0.isArchived } }
    private var archived: [ExportCategoryStat] { stats.filter(\.isArchived) }

    private var selectedSessions: Int {
        stats.filter { selection.contains($0.id) }.reduce(0) { $0 + $1.sessions }
    }

    private var allActiveSelected: Bool {
        !active.isEmpty && active.allSatisfy { selection.contains($0.id) }
    }

    private var someActiveSelected: Bool {
        active.contains { selection.contains($0.id) } && !allActiveSelected
    }

    var body: some View {
        PickerSheet(
            title: "Categories",
            subhead: "\(selection.count) of \(stats.count) selected · \(selectedSessions) session\(selectedSessions == 1 ? "" : "s")"
        ) {
            ExportCard {
                allCategoriesRow
                ForEach(active) { stat in
                    Divider()
                    categoryRow(stat)
                }
            }

            if !archived.isEmpty {
                Text("ARCHIVED")
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
                ExportCard {
                    ForEach(Array(archived.enumerated()), id: \.element.id) { index, stat in
                        if index > 0 { Divider() }
                        categoryRow(stat)
                    }
                }
                Text("Archived categories are off by default but their history still exists — tick one to include it.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }

            Text("Deselecting a category removes its rows from the file and lowers every count on the export screen.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color(.tertiarySystemFill)))
                .padding(.top, 4)
        }
    }

    private var allCategoriesRow: some View {
        Button {
            if allActiveSelected {
                // Never leave the export with nothing to write.
                let remaining = selection.subtracting(active.map(\.id))
                if !remaining.isEmpty { selection = remaining }
            } else {
                selection.formUnion(active.map(\.id))
            }
        } label: {
            HStack(spacing: 12) {
                checkbox(state: allActiveSelected ? .checked : (someActiveSelected ? .mixed : .unchecked))
                Text("All categories")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func categoryRow(_ stat: ExportCategoryStat) -> some View {
        let isSelected = selection.contains(stat.id)
        let isLastSelected = isSelected && selection.count == 1
        return Button {
            if isSelected {
                guard !isLastSelected else { return }
                selection.remove(stat.id)
            } else {
                selection.insert(stat.id)
            }
        } label: {
            HStack(spacing: 12) {
                checkbox(state: isSelected ? .checked : .unchecked)
                Circle()
                    .fill(colourFor(stat.colour))
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.name)
                        .font(.system(size: 16, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    Text(meta(stat))
                        .font(.system(size: 13))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLastSelected)
    }

    private func meta(_ stat: ExportCategoryStat) -> String {
        var parts = ["\(stat.sessions) session\(stat.sessions == 1 ? "" : "s")", formatHours(stat.seconds)]
        if let archivedAt = stat.archivedAt {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM yyyy"
            parts.append("archived \(formatter.string(from: archivedAt))")
        }
        return parts.joined(separator: " · ")
    }

    private enum CheckState { case checked, unchecked, mixed }

    private func checkbox(state: CheckState) -> some View {
        ZStack {
            switch state {
            case .checked:
                Circle().fill(Color.accentColor)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
            case .mixed:
                Circle().fill(Color.accentColor)
                RoundedRectangle(cornerRadius: 1)
                    .fill(.white)
                    .frame(width: 10, height: 2)
            case .unchecked:
                Circle().strokeBorder(Color.secondary.opacity(0.5), lineWidth: 2)
            }
        }
        .frame(width: 22, height: 22)
    }
}

// MARK: - Custom range

struct CustomRangePickerSheet: View {
    @Binding var start: Date
    @Binding var end: Date
    let summary: ExportRangeSummary
    let rangeLabel: String

    private enum Endpoint { case start, end }
    @State private var editing: Endpoint = .start

    private var shortcuts: [ExportShortcut] { exportShortcuts() }
    private var matched: ExportShortcut? { matchedShortcut(shortcuts, start: start, end: end) }

    var body: some View {
        PickerSheet(
            title: "Custom range",
            subhead: "\(summary.sessions) session\(summary.sessions == 1 ? "" : "s") · \(rangeLabel)"
        ) {
            ExportCard {
                endpointRow("From", date: start, endpoint: .start)
                Divider()
                endpointRow("To", date: end, endpoint: .end)
                Divider()
                DatePicker(
                    "",
                    selection: editing == .start ? $start : $end,
                    in: ...Date(),
                    displayedComponents: .date
                )
                .datePickerStyle(.wheel)
                .labelsHidden()
                .padding(.top, 6)
                .padding(.bottom, 10)
            }

            shortcutChips

            inThisRangeCard

            Text("Picking a To date before From swaps them rather than erroring.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
        }
        .onChange(of: start) { _, _ in normalise() }
        .onChange(of: end) { _, _ in normalise() }
    }

    /// Setting To before From swaps them rather than erroring.
    private func normalise() {
        if start > end { swap(&start, &end) }
    }

    private func endpointRow(_ label: String, date: Date, endpoint: Endpoint) -> some View {
        let isActive = editing == endpoint
        return Button {
            editing = endpoint
        } label: {
            HStack {
                Text(label).font(.system(size: 16, weight: .medium)).foregroundStyle(.primary)
                Spacer()
                Text(date.formatted(date: .abbreviated, time: .omitted))
                    .font(.system(size: 16, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isActive ? Color.accentColor : Color.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 9)
                            .fill(isActive ? Color.accentColor.opacity(0.12) : Color(.tertiarySystemFill))
                    )
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var shortcutChips: some View {
        FlowRow(spacing: 8) {
            ForEach(shortcuts) { shortcut in
                let isMatched = matched?.id == shortcut.id
                Button {
                    start = shortcut.start
                    end = shortcut.end
                } label: {
                    Text(shortcut.title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(isMatched ? Color.white : Color.secondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule().fill(isMatched ? Color.accentColor : Color(.tertiarySystemFill))
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var inThisRangeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("In this range").font(.system(size: 15, weight: .semibold))
                Spacer()
                Text("\(summary.sessions) session\(summary.sessions == 1 ? "" : "s")")
                    .font(.system(size: 15, weight: .bold))
                    .monospacedDigit()
            }

            if summary.byCategory.isEmpty {
                Text("No sessions in this range")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(summary.byCategory) { stat in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(colourFor(stat.colour))
                                .frame(width: 8, height: 8)
                            Text(stat.name)
                                .font(.system(size: 14, weight: .medium))
                                .lineLimit(1)
                                .frame(width: 62, alignment: .leading)
                            GeometryReader { geo in
                                let share = summary.totalSeconds > 0 ? stat.seconds / summary.totalSeconds : 0
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color(.tertiarySystemFill))
                                    Capsule().fill(colourFor(stat.colour))
                                        .frame(width: geo.size.width * share)
                                }
                            }
                            .frame(height: 6)
                            Text(formatHours(stat.seconds))
                                .font(.system(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 52, alignment: .trailing)
                        }
                    }
                }
                .accessibilityHidden(false)

                Divider()
                Text("\(summary.daysWithSessions) of \(summary.totalDays) days have sessions · \(formatHours(summary.totalSeconds)) total")
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
    }
}

/// Wrapping row of chips.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
