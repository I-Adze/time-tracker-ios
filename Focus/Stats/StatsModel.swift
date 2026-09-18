//
//  StatsModel.swift
//  Focus
//
//  Derives the Stats screen summary from raw sessions, a granularity and an
//  offset. The list below the summary reshapes per granularity.
//

import Foundation
import SwiftUI

struct CategoryStat: Identifiable {
    let tag: Tag?
    let seconds: TimeInterval
    let percent: Int

    var id: String { tag?.uuid.uuidString ?? "none" }
    var name: String { tag?.name ?? "No Tag" }
}

struct DaySessions: Identifiable {
    let day: Date
    let total: TimeInterval
    let sessions: [Session]

    var id: Date { day }
}

/// A day (Month view) or month (Year view) collapsed to a single row.
struct AggregateRow: Identifiable {
    let id: String
    let title: String
    let meta: String
    let total: TimeInterval
    let colour: Color
}

enum StatsList {
    case sessions(groups: [DaySessions])          // Day, Week
    case aggregate(header: String, rows: [AggregateRow])  // Month, Year
}

struct StatsSummary {
    let total: TimeInterval
    let categories: [CategoryStat]
    let coverageLabel: String
    let avgPerDay: TimeInterval
    let deltaPercent: Double?     // vs immediately preceding period; nil if it had no data
    let listTitle: String
    let list: StatsList
    let sessionCount: Int
}

@MainActor
func computeStats(
    sessions: [Session],
    period: StatsPeriod,
    offset: Int = 0,
    now: Date = Date(),
    calendar: Calendar = .current
) -> StatsSummary {
    let range = period.range(offset: offset, now: now, calendar: calendar)
    let previous = period.range(offset: offset + 1, now: now, calendar: calendar)

    let inRange = sessions.filter { range.contains($0.startDate) }
    let total = inRange.reduce(0) { $0 + $1.duration }

    let categories = Dictionary(grouping: inRange, by: { $0.tag })
        .map { tag, group -> CategoryStat in
            let seconds = group.reduce(0) { $0 + $1.duration }
            let percent = total > 0 ? Int((seconds / total * 100).rounded()) : 0
            return CategoryStat(tag: tag, seconds: seconds, percent: percent)
        }
        .sorted { $0.seconds > $1.seconds }

    let previousTotal = sessions
        .filter { previous.contains($0.startDate) }
        .reduce(0) { $0 + $1.duration }
    let deltaPercent = previousTotal > 0 ? (total - previousTotal) / previousTotal * 100 : nil

    // Averages for the current ("to date") period count only elapsed days.
    let effectiveDays: Int
    if range.contains(now) {
        let elapsed = (calendar.dateComponents([.day], from: range.start, to: now).day ?? 0) + 1
        effectiveDays = min(max(1, elapsed), range.dayCount)
    } else {
        effectiveDays = range.dayCount
    }

    return StatsSummary(
        total: total,
        categories: categories,
        coverageLabel: coverageLabel(period: period, range: range, inRange: inRange, calendar: calendar),
        avgPerDay: total / Double(effectiveDays),
        deltaPercent: deltaPercent,
        listTitle: period.listTitle,
        list: buildList(period: period, range: range, inRange: inRange, calendar: calendar),
        sessionCount: inRange.count
    )
}

// MARK: - Empty state: nearest tracked period

struct JumpTarget {
    let offset: Int
    let label: String   // "Jump to 25 – 31 Aug"
    let meta: String    // "Last tracked week · 21h 05m"
}

/// Nearest period (same granularity) that has data, searched newer-first then
/// older. Returns nil when the account has no sessions at all.
@MainActor
func nearestTracked(
    sessions: [Session],
    period: StatsPeriod,
    offset: Int,
    now: Date = Date(),
    calendar: Calendar = .current
) -> JumpTarget? {
    guard !sessions.isEmpty else { return nil }

    let dataOffsets = Set(sessions.map { periodOffset(of: $0.startDate, period: period, now: now, calendar: calendar) })
    guard let target = nearestOffset(from: offset, in: dataOffsets) else { return nil }

    let range = period.range(offset: target, now: now, calendar: calendar)
    let total = sessions.filter { range.contains($0.startDate) }.reduce(0) { $0 + $1.duration }

    let word = period.periodWord
    let qualifier: String
    if target == dataOffsets.min() {
        qualifier = "Last tracked \(word)"
    } else if target == dataOffsets.max() {
        qualifier = "First tracked \(word)"
    } else {
        qualifier = word.capitalized
    }

    return JumpTarget(
        offset: target,
        label: "Jump to \(period.jumpLabel(offset: target, now: now, calendar: calendar))",
        meta: "\(qualifier) · \(DurationFormat.short(total))"
    )
}

private func periodOffset(of date: Date, period: StatsPeriod, now: Date, calendar: Calendar) -> Int {
    switch period {
    case .day:
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
    case .week:
        let weekStart: (Date) -> Date = { calendar.dateInterval(of: .weekOfYear, for: $0)?.start ?? calendar.startOfDay(for: $0) }
        let days = calendar.dateComponents([.day], from: weekStart(date), to: weekStart(now)).day ?? 0
        return days / 7
    case .month:
        let monthStart: (Date) -> Date = { calendar.date(from: calendar.dateComponents([.year, .month], from: $0)) ?? $0 }
        return calendar.dateComponents([.month], from: monthStart(date), to: monthStart(now)).month ?? 0
    case .year:
        let yearStart: (Date) -> Date = { calendar.date(from: calendar.dateComponents([.year], from: $0)) ?? $0 }
        return calendar.dateComponents([.year], from: yearStart(date), to: yearStart(now)).year ?? 0
    }
}

private func nearestOffset(from offset: Int, in set: Set<Int>) -> Int? {
    guard !set.isEmpty else { return nil }
    if set.contains(offset) { return offset }
    let maxDistance = set.map { abs($0 - offset) }.max() ?? 0
    for distance in 1...max(1, maxDistance) {
        if set.contains(offset - distance) { return offset - distance }  // newer
        if set.contains(offset + distance) { return offset + distance }  // older
    }
    return nil
}

// MARK: - Coverage label

private func coverageLabel(period: StatsPeriod, range: DateRange, inRange: [Session], calendar: Calendar) -> String {
    switch period {
    case .day:
        guard let first = inRange.map(\.startDate).min(),
              let lastSession = inRange.max(by: { $0.startDate < $1.startDate }) else {
            return "No sessions"
        }
        let end = lastSession.startDate.addingTimeInterval(lastSession.duration)
        let formatter = DateFormatter(); formatter.dateFormat = "HH:mm"
        return "Tracked \(formatter.string(from: first)) – \(formatter.string(from: end))"
    case .week:
        let days = Set(inRange.map { calendar.startOfDay(for: $0.startDate) }).count
        return "\(days) of 7 days tracked"
    case .month:
        let days = Set(inRange.map { calendar.startOfDay(for: $0.startDate) }).count
        let inMonth = calendar.range(of: .day, in: .month, for: range.start)?.count ?? 30
        return "\(days) of \(inMonth) days tracked"
    case .year:
        let months = Set(inRange.map { calendar.component(.month, from: $0.startDate) }).count
        return "\(months) month\(months == 1 ? "" : "s") tracked"
    }
}

// MARK: - List shapes

private func buildList(period: StatsPeriod, range: DateRange, inRange: [Session], calendar: Calendar) -> StatsList {
    switch period {
    case .day, .week:
        let groups = Dictionary(grouping: inRange, by: { calendar.startOfDay(for: $0.startDate) })
            .map { day, group in
                DaySessions(
                    day: day,
                    total: group.reduce(0) { $0 + $1.duration },
                    sessions: group.sorted { $0.startDate > $1.startDate }
                )
            }
            .sorted { $0.day > $1.day }
        return .sessions(groups: groups)

    case .month:
        let title = DateFormatter.month(from: range.start).uppercased()
        let rows = Dictionary(grouping: inRange, by: { calendar.startOfDay(for: $0.startDate) })
            .map { day, group -> (date: Date, row: AggregateRow) in
                let count = group.count
                let names = categoryNames(group)
                let row = AggregateRow(
                    id: "\(day.timeIntervalSince1970)",
                    title: DateFormatter.dayMonth(from: day),
                    meta: "\(count) session\(count == 1 ? "" : "s") · \(names.joined(separator: ", "))",
                    total: group.reduce(0) { $0 + $1.duration },
                    colour: dominantColour(group)
                )
                return (day, row)
            }
            .sorted { $0.row.total > $1.row.total }
            .map(\.row)
        return .aggregate(header: "TOP DAYS IN \(title)", rows: rows)

    case .year:
        let yearName = DateFormatter.year(from: range.start)
        let rows = Dictionary(grouping: inRange, by: { monthStart(of: $0.startDate, calendar: calendar) })
            .map { month, group -> (date: Date, row: AggregateRow) in
                let trackedDays = Set(group.map { calendar.startOfDay(for: $0.startDate) }).count
                let row = AggregateRow(
                    id: "\(month.timeIntervalSince1970)",
                    title: DateFormatter.month(from: month),
                    meta: "\(trackedDays) tracked day\(trackedDays == 1 ? "" : "s")",
                    total: group.reduce(0) { $0 + $1.duration },
                    colour: dominantColour(group)
                )
                return (month, row)
            }
            .sorted { $0.date > $1.date }
            .map(\.row)
        return .aggregate(header: "\(yearName) BY MONTH", rows: rows)
    }
}

// MARK: - Helpers

private func monthStart(of date: Date, calendar: Calendar) -> Date {
    calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
}

private func categoryNames(_ sessions: [Session]) -> [String] {
    Dictionary(grouping: sessions, by: { $0.tag })
        .map { tag, group in (name: tag?.name ?? "No Tag", seconds: group.reduce(0) { $0 + $1.duration }) }
        .sorted { $0.seconds > $1.seconds }
        .map(\.name)
}

private func dominantColour(_ sessions: [Session]) -> Color {
    let byTag = Dictionary(grouping: sessions, by: { $0.tag })
    let top = byTag.max { a, b in
        a.value.reduce(0) { $0 + $1.duration } < b.value.reduce(0) { $0 + $1.duration }
    }
    let dominantTag = top?.key ?? nil
    return dominantTag.map { colourFor($0.colour) } ?? Color(.systemGray3)
}

private extension DateFormatter {
    static func string(_ format: String, from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
    static func dayMonth(from date: Date) -> String { string("EEE d MMM", from: date) }
    static func month(from date: Date) -> String { string("MMMM", from: date) }
    static func year(from date: Date) -> String { string("yyyy", from: date) }
}
