//
//  SessionHistory.swift
//  Focus
//
//  Groups every session into days for the All sessions list. A session that
//  crosses midnight appears under each day it touches, counting only that
//  day's share, so a day's total never passes 24 hours.
//

import SwiftData
import SwiftUI

struct HistoryRow: Identifiable {
    struct Key: Hashable {
        let session: PersistentIdentifier
        let part: Int
    }

    let session: Session
    /// Where this row's part begins: the session start, or midnight for a continuation.
    let partStart: Date
    /// Time on this row's day.
    let seconds: TimeInterval
    let part: Int
    let partCount: Int
    let start: Date
    let end: Date
    let isLive: Bool

    var id: Key { Key(session: session.persistentModelID, part: part) }
    var isContinuation: Bool { part > 0 }

    /// The line under the tag name, e.g. "09:00 – 11:10 · Quarterly report",
    /// "22:40 – 00:55 next day · 2h 15m in all" or "Continued from Wed 22:40 · ends 00:55".
    func subtitle(calendar: Calendar = .current) -> String {
        let time = DateFormatter(); time.dateFormat = "HH:mm"; time.timeZone = calendar.timeZone
        let weekday = DateFormatter(); weekday.dateFormat = "EEE"; weekday.timeZone = calendar.timeZone
        let endText = isLive ? "now" : time.string(from: end)
        let isLast = part == partCount - 1

        var parts: [String]
        if isContinuation {
            let from = "Continued from \(weekday.string(from: start)) \(time.string(from: start))"
            if isLast {
                parts = [from, isLive ? "still running" : "ends \(endText)"]
            } else {
                parts = [from, "ends \(weekday.string(from: end)) \(endText)"]
            }
        } else if partCount > 1 {
            let range: String
            if isLive {
                range = "\(time.string(from: start)) – now"
            } else if partCount == 2 {
                range = "\(time.string(from: start)) – \(endText) next day"
            } else {
                range = "\(time.string(from: start)) – \(weekday.string(from: end)) \(endText)"
            }
            parts = [range, "\(DurationFormat.short(end.timeIntervalSince(start))) \(isLive ? "so far" : "in all")"]
        } else {
            parts = ["\(time.string(from: start)) – \(endText)"]
        }

        // The note goes on the row where the session starts.
        if !isContinuation, let note = session.notes, !note.isEmpty {
            parts.append(note)
        }
        return parts.joined(separator: " · ")
    }
}

struct HistoryDay: Identifiable {
    let day: Date
    let rows: [HistoryRow]
    var id: Date { day }
    var total: TimeInterval { rows.reduce(0) { $0 + $1.seconds } }
}

/// Newest day first, and the newest part first within each day.
func historyDays(_ sessions: [Session], now: Date = Date(), calendar: Calendar = .current) -> [HistoryDay] {
    var byDay: [Date: [HistoryRow]] = [:]
    for session in sessions {
        let isLive = session.timerState != nil
        let start = session.startDate
        let end = isLive ? max(now, start) : start.addingTimeInterval(session.duration)
        var split = SessionDraft(tag: nil, start: start, end: end).daySplit(calendar: calendar)
        if split.isEmpty { split = [(calendar.startOfDay(for: start), 0)] }

        for (index, piece) in split.enumerated() {
            byDay[piece.day, default: []].append(HistoryRow(
                session: session,
                partStart: index == 0 ? start : piece.day,
                seconds: piece.seconds,
                part: index,
                partCount: split.count,
                start: start,
                end: end,
                isLive: isLive
            ))
        }
    }
    return byDay
        .map { HistoryDay(day: $0.key, rows: $0.value.sorted { $0.partStart > $1.partStart }) }
        .sorted { $0.day > $1.day }
}

/// Sessions matching the tag filter and a search of their notes.
func filterSessions(_ sessions: [Session], tag: PersistentIdentifier?, search: String) -> [Session] {
    let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
    return sessions.filter { session in
        if let tag, session.tag?.persistentModelID != tag { return false }
        if !query.isEmpty {
            return session.notes?.localizedStandardContains(query) ?? false
        }
        return true
    }
}
