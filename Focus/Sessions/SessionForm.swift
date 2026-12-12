//
//  SessionForm.swift
//  Focus
//
//  The editable fields shared by Add session and Session detail, plus the
//  draft they edit. Edits stay in the draft until the sheet is saved.
//

import SwiftData
import SwiftUI

// MARK: - Draft

struct SessionDraft {
    var tag: Tag?
    var start: Date
    var end: Date
    var notes: String = ""

    init(tag: Tag?, start: Date, end: Date, notes: String = "") {
        self.tag = tag
        self.start = start
        self.end = end
        self.notes = notes
    }

    init(session: Session) {
        self.init(
            tag: session.tag,
            start: session.startDate,
            end: session.startDate.addingTimeInterval(session.duration),
            notes: session.notes ?? ""
        )
    }

    /// The hour ending now, with the end rounded down to 5 minutes (10:23 → 09:20–10:20).
    static func lastHour(tag: Tag?, now: Date = Date(), calendar: Calendar = .current) -> SessionDraft {
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        parts.minute = (parts.minute ?? 0) / 5 * 5
        let end = calendar.date(from: parts) ?? now
        return SessionDraft(tag: tag, start: end.addingTimeInterval(-3600), end: end)
    }

    /// 09:00–10:00 on the given day, for adding to a past period.
    static func morning(of day: Date, tag: Tag?, calendar: Calendar = .current) -> SessionDraft {
        let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
        return SessionDraft(tag: tag, start: start, end: start.addingTimeInterval(3600))
    }

    var duration: TimeInterval { end.timeIntervalSince(start) }

    var endsBeforeStart: Bool { duration <= 0 }

    func isValid(now: Date = Date()) -> Bool {
        !endsBeforeStart && end <= now
    }

    /// Time on each calendar day the session touches, cut at midnight.
    func daySplit(calendar: Calendar = .current) -> [(day: Date, seconds: TimeInterval)] {
        guard !endsBeforeStart else { return [] }
        var parts: [(day: Date, seconds: TimeInterval)] = []
        var day = calendar.startOfDay(for: start)
        var cursor = start
        while cursor < end {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            let segmentEnd = min(end, next)
            parts.append((day, segmentEnd.timeIntervalSince(cursor)))
            cursor = segmentEnd
            day = next
        }
        return parts
    }

    /// The first other session whose time overlaps this one. A running session ends now.
    func overlapping(in sessions: [Session], excluding: Session? = nil, now: Date = Date()) -> Session? {
        guard !endsBeforeStart else { return nil }
        return sessions.first { other in
            if let excluding, other.persistentModelID == excluding.persistentModelID { return false }
            let otherEnd = other.timerState != nil ? now : other.startDate.addingTimeInterval(other.duration)
            return start < otherEnd && end > other.startDate
        }
    }

    func apply(to session: Session) {
        session.tag = tag
        session.startDate = start
        session.duration = duration
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        session.notes = trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - Form

struct SessionForm<Header: View, Footer: View>: View {
    @Binding var draft: SessionDraft
    let tags: [Tag]
    let overlap: Session?
    @ViewBuilder var header: Header
    @ViewBuilder var footer: Footer

    var body: some View {
        Form {
            header

            Section("Tag") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(tags) { tag in
                            TagChip(tag: tag, isSelected: tag.persistentModelID == draft.tag?.persistentModelID) {
                                draft.tag = tag
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }

            Section {
                DatePicker("Starts", selection: $draft.start, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                    .accessibilityIdentifier("starts")
                DatePicker("Ends", selection: $draft.end, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                    .accessibilityIdentifier("ends")
                HStack {
                    Text("Duration")
                    Spacer()
                    if draft.daySplit().count > 1 {
                        Text("Overnight")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.indigo)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.indigo.opacity(0.12)))
                    }
                    Text(draft.endsBeforeStart ? "—" : DurationFormat.short(draft.duration))
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(draft.endsBeforeStart ? Color.red : Color.primary)
                }
            } header: {
                Text("When")
            } footer: {
                whenMessage
            }

            Section("Note") {
                TextField("What did you work on? (optional)", text: $draft.notes, axis: .vertical)
                    .lineLimit(3...6)
                    .accessibilityIdentifier("note")
            }

            footer
        }
    }

    @ViewBuilder
    private var whenMessage: some View {
        if draft.endsBeforeStart {
            Text("Ends before it starts. Change a date or time to save.")
                .fontWeight(.semibold)
                .foregroundStyle(.red)
        } else if let overlap {
            Label {
                Text("**Overlaps \(overlap.tag?.name ?? "No Tag"), \(overlapRange(overlap)).** Both sessions will count towards your stats. Shorten this one or edit the other.")
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
            }
            .foregroundStyle(Color.orange)
        } else if draft.daySplit().count > 1 {
            Text(splitText)
        }
    }

    private var splitText: String {
        let weekday = DateFormatter()
        weekday.dateFormat = "EEE"
        return draft.daySplit()
            .map { "\(DurationFormat.short($0.seconds)) on \(weekday.string(from: $0.day))" }
            .joined(separator: " · ")
    }

    private func overlapRange(_ session: Session) -> String {
        let day = DateFormatter(); day.dateFormat = "EEE"
        let time = DateFormatter(); time.dateFormat = "HH:mm"
        let end = session.timerState != nil ? Date() : session.startDate.addingTimeInterval(session.duration)
        let endDay = Calendar.current.isDate(session.startDate, inSameDayAs: end) ? "" : "\(day.string(from: end)) "
        return "\(day.string(from: session.startDate)) \(time.string(from: session.startDate)) – \(endDay)\(time.string(from: end))"
    }
}

// MARK: - Tag chip

struct TagChip: View {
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
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier("tagChip.\(tag.name)")
    }
}

/// Tags that can be picked: unarchived ones, plus the draft's own tag if it was archived.
func pickableTags(_ tags: [Tag], keeping current: Tag?) -> [Tag] {
    tags.filter { $0.archivedAt == nil || $0.persistentModelID == current?.persistentModelID }
}
