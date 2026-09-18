//
//  StatsPeriod.swift
//  Focus
//
//  The Day / Week / Month / Year granularity, offset-based range maths, and
//  the navigator's relative/absolute labels.
//

import Foundation

enum StatsPeriod: String, CaseIterable, Identifiable {
    case day = "Day"
    case week = "Week"
    case month = "Month"
    case year = "Year"

    var id: String { rawValue }

    var listTitle: String {
        switch self {
        case .day:   return "Sessions"
        case .week:  return "Recent sessions"
        case .month: return "Busiest days"
        case .year:  return "By month"
        }
    }

    var periodWord: String {
        switch self {
        case .day:   return "day"
        case .week:  return "week"
        case .month: return "month"
        case .year:  return "year"
        }
    }
}

struct DateRange {
    let start: Date
    let end: Date  // exclusive

    func contains(_ date: Date) -> Bool { date >= start && date < end }

    var dayCount: Int {
        max(1, Calendar.current.dateComponents([.day], from: start, to: end).day ?? 1)
    }
}

extension StatsPeriod {
    /// Range for this granularity, `offset` whole periods back from now (0 = current).
    func range(offset: Int = 0, now: Date = Date(), calendar: Calendar = .current) -> DateRange {
        switch self {
        case .day:
            let base = calendar.startOfDay(for: now)
            let start = calendar.date(byAdding: .day, value: -offset, to: base)!
            return DateRange(start: start, end: calendar.date(byAdding: .day, value: 1, to: start)!)
        case .week:
            let base = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? calendar.startOfDay(for: now)
            let start = calendar.date(byAdding: .day, value: -7 * offset, to: base)!
            return DateRange(start: start, end: calendar.date(byAdding: .day, value: 7, to: start)!)
        case .month:
            let base = calendar.dateInterval(of: .month, for: now)?.start ?? calendar.startOfDay(for: now)
            let start = calendar.date(byAdding: .month, value: -offset, to: base)!
            return DateRange(start: start, end: calendar.date(byAdding: .month, value: 1, to: start)!)
        case .year:
            let base = calendar.dateInterval(of: .year, for: now)?.start ?? calendar.startOfDay(for: now)
            let start = calendar.date(byAdding: .year, value: -offset, to: base)!
            return DateRange(start: start, end: calendar.date(byAdding: .year, value: 1, to: start)!)
        }
    }

    /// Navigator centre label, top line: relative wording for the nearest periods.
    func navigatorPrimary(offset: Int, now: Date = Date(), calendar: Calendar = .current) -> String {
        let range = range(offset: offset, now: now, calendar: calendar)
        let formatter = DateFormatter()
        switch self {
        case .day:
            if offset == 0 { return "Today" }
            if offset == 1 { return "Yesterday" }
            formatter.dateFormat = "EEE d MMM"
            return formatter.string(from: range.start)
        case .week:
            if offset == 0 { return "This week" }
            if offset == 1 { return "Last week" }
            let last = calendar.date(byAdding: .day, value: -1, to: range.end)!
            let day = DateFormatter(); day.dateFormat = "d"
            let dayMonth = DateFormatter(); dayMonth.dateFormat = "d MMM"
            return "\(day.string(from: range.start)) – \(dayMonth.string(from: last))"
        case .month:
            formatter.dateFormat = "MMMM"
            return formatter.string(from: range.start)
        case .year:
            formatter.dateFormat = "yyyy"
            return formatter.string(from: range.start)
        }
    }

    /// Navigator centre label, bottom line: the absolute range or qualifier.
    func navigatorSecondary(offset: Int, now: Date = Date(), calendar: Calendar = .current) -> String {
        let range = range(offset: offset, now: now, calendar: calendar)
        let formatter = DateFormatter()
        switch self {
        case .day:
            formatter.dateFormat = "EEE d MMM yyyy"
            return formatter.string(from: range.start)
        case .week:
            let last = calendar.date(byAdding: .day, value: -1, to: range.end)!
            let day = DateFormatter(); day.dateFormat = "d"
            let dayMonthYear = DateFormatter(); dayMonthYear.dateFormat = "d MMM yyyy"
            return "\(day.string(from: range.start)) – \(dayMonthYear.string(from: last))"
        case .month:
            formatter.dateFormat = "MMMM yyyy"
            return formatter.string(from: range.start)
        case .year:
            formatter.dateFormat = "yyyy"
            let year = formatter.string(from: range.start)
            return offset == 0 ? "\(year) · to date" : "Full year"
        }
    }

    /// Concise absolute label used by the empty-state "Jump to …" row.
    func jumpLabel(offset: Int, now: Date = Date(), calendar: Calendar = .current) -> String {
        let range = range(offset: offset, now: now, calendar: calendar)
        let formatter = DateFormatter()
        switch self {
        case .day:
            formatter.dateFormat = "EEE d MMM"
            return formatter.string(from: range.start)
        case .week:
            let last = calendar.date(byAdding: .day, value: -1, to: range.end)!
            let day = DateFormatter(); day.dateFormat = "d"
            let dayMonth = DateFormatter(); dayMonth.dateFormat = "d MMM"
            return "\(day.string(from: range.start)) – \(dayMonth.string(from: last))"
        case .month:
            formatter.dateFormat = "MMMM yyyy"
            return formatter.string(from: range.start)
        case .year:
            formatter.dateFormat = "yyyy"
            return formatter.string(from: range.start)
        }
    }
}

/// Day-group header, e.g. "TODAY · 3H 01M", "YESTERDAY · 9H 14M", "WED 9 SEP · 6H 12M".
func dayHeaderLabel(_ day: Date, total: TimeInterval, calendar: Calendar = .current) -> String {
    let name: String
    if calendar.isDateInToday(day) {
        name = "TODAY"
    } else if calendar.isDateInYesterday(day) {
        name = "YESTERDAY"
    } else {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE d MMM"
        name = formatter.string(from: day).uppercased()
    }
    return "\(name) · \(DurationFormat.shortUpper(total))"
}
