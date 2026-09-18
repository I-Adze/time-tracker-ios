//
//  ExportModel.swift
//  Focus
//
//  Configuration and CSV generation for the export flow. Rows are plain values
//  so generation can run off the main actor, away from the SwiftData models.
//

import Foundation

// MARK: - Configuration

enum ExportRangeKind: String, CaseIterable, Identifiable {
    case everything, thisYear

    var id: String { rawValue }

    var title: String {
        switch self {
        case .everything: return "Everything"
        case .thisYear:   return "This year"
        }
    }
}

enum ExportGranularity: String, CaseIterable, Identifiable {
    case session, dayCategory

    var id: String { rawValue }

    var title: String {
        switch self {
        case .session:     return "Session"
        case .dayCategory: return "Day and category"
        }
    }

    var detail: String {
        switch self {
        case .session:     return "Every start and end time"
        case .dayCategory: return "Daily totals, ready to pivot"
        }
    }
}

enum ExportDateFormat: String, CaseIterable, Identifiable {
    case iso, locale

    var id: String { rawValue }

    var title: String {
        switch self {
        case .iso:    return "ISO 8601"
        case .locale: return "Locale short"
        }
    }

    func string(from date: Date) -> String {
        let formatter = DateFormatter()
        switch self {
        case .iso:    formatter.dateFormat = "yyyy-MM-dd"
        case .locale: formatter.dateStyle = .short
        }
        return formatter.string(from: date)
    }
}

struct ExportConfig {
    var rangeKind: ExportRangeKind = .thisYear
    var granularity: ExportGranularity = .session
    var includeNotes = true
    var includeSeconds = false
    var dateFormat: ExportDateFormat = .iso
}

/// One session flattened to plain values, safe to hand to a background task.
struct ExportRow {
    let start: Date
    let duration: TimeInterval
    let category: String
    let note: String
}

// MARK: - Range

func exportRange(
    kind: ExportRangeKind,
    earliest: Date?,
    now: Date = Date(),
    calendar: Calendar = .current
) -> DateRange {
    let endExclusive = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        ?? calendar.startOfDay(for: now)
    switch kind {
    case .everything:
        let start = calendar.startOfDay(for: earliest ?? now)
        return DateRange(start: start, end: endExclusive)
    case .thisYear:
        let start = calendar.dateInterval(of: .year, for: now)?.start ?? calendar.startOfDay(for: now)
        return DateRange(start: start, end: endExclusive)
    }
}

/// e.g. "1 Jan – 12 Sep 2026"
func exportRangeLabel(_ range: DateRange, calendar: Calendar = .current) -> String {
    let last = calendar.date(byAdding: .day, value: -1, to: range.end) ?? range.end
    let from = DateFormatter(); from.dateFormat = "d MMM"
    let to = DateFormatter(); to.dateFormat = "d MMM yyyy"
    return "\(from.string(from: range.start)) – \(to.string(from: last))"
}

/// e.g. "since Mar 2025"
func exportSinceLabel(earliest: Date?) -> String? {
    guard let earliest else { return nil }
    let formatter = DateFormatter(); formatter.dateFormat = "MMM yyyy"
    return "since \(formatter.string(from: earliest))"
}

func exportFilename(now: Date = Date()) -> String {
    let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"
    return "time-tracker-\(formatter.string(from: now)).csv"
}

// MARK: - Row counts

func sessionRowCount(_ rows: [ExportRow]) -> Int { rows.count }

func dayCategoryRowCount(_ rows: [ExportRow], calendar: Calendar = .current) -> Int {
    Set(rows.map { "\(calendar.startOfDay(for: $0.start).timeIntervalSince1970)|\($0.category)" }).count
}

func exportRowCount(_ rows: [ExportRow], granularity: ExportGranularity) -> Int {
    switch granularity {
    case .session:     return sessionRowCount(rows)
    case .dayCategory: return dayCategoryRowCount(rows)
    }
}

// MARK: - CSV

struct CSVExport {
    let data: Data
    let rowCount: Int
}

func csvHeader(_ config: ExportConfig) -> [String] {
    switch config.granularity {
    case .session:
        var columns = ["date", "start", "end", "duration"]
        if config.includeSeconds { columns.append("duration_seconds") }
        columns.append("category")
        if config.includeNotes { columns.append("note") }
        return columns
    case .dayCategory:
        var columns = ["date", "category", "duration"]
        if config.includeSeconds { columns.append("duration_seconds") }
        columns.append("sessions")
        return columns
    }
}

private func csvField(_ value: String) -> String {
    let needsQuoting = value.contains { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }
    guard needsQuoting else { return value }
    return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
}

/// Rows as field arrays, ascending by start time.
func csvRows(_ rows: [ExportRow], config: ExportConfig, calendar: Calendar = .current) -> [[String]] {
    let time = DateFormatter(); time.dateFormat = "HH:mm"

    switch config.granularity {
    case .session:
        return rows.sorted { $0.start < $1.start }.map { row in
            // A session crossing midnight stays one row; end simply falls on the next date.
            let end = row.start.addingTimeInterval(row.duration)
            var fields = [
                config.dateFormat.string(from: row.start),
                time.string(from: row.start),
                time.string(from: end),
                DurationFormat.short(row.duration),
            ]
            if config.includeSeconds { fields.append(String(Int(row.duration.rounded()))) }
            fields.append(row.category)
            if config.includeNotes { fields.append(row.note) }
            return fields
        }

    case .dayCategory:
        struct Key: Hashable { let day: Date; let category: String }
        var totals: [Key: (seconds: TimeInterval, count: Int)] = [:]
        for row in rows {
            let key = Key(day: calendar.startOfDay(for: row.start), category: row.category)
            var entry = totals[key] ?? (seconds: 0, count: 0)
            entry.seconds += row.duration
            entry.count += 1
            totals[key] = entry
        }
        return totals
            .sorted { ($0.key.day, $0.key.category) < ($1.key.day, $1.key.category) }
            .map { key, value in
                var fields = [
                    config.dateFormat.string(from: key.day),
                    key.category,
                    DurationFormat.short(value.seconds),
                ]
                if config.includeSeconds { fields.append(String(Int(value.seconds.rounded()))) }
                fields.append(String(value.count))
                return fields
            }
    }
}

func csvLine(_ fields: [String]) -> String {
    fields.map(csvField).joined(separator: ",")
}

/// Builds the file, yielding periodically so the progress UI stays live and the
/// build stays cancellable. Returns nil if cancelled.
@MainActor
func buildCSV(
    rows: [ExportRow],
    config: ExportConfig,
    onProgress: (Int, Int) -> Void = { _, _ in }
) async -> CSVExport? {
    let dataRows = csvRows(rows, config: config)
    var lines = [csvHeader(config).joined(separator: ",")]
    for (index, fields) in dataRows.enumerated() {
        if Task.isCancelled { return nil }
        lines.append(csvLine(fields))
        if index % 100 == 0 {
            onProgress(index + 1, dataRows.count)
            await Task.yield()
        }
    }
    onProgress(dataRows.count, dataRows.count)

    let text = lines.joined(separator: "\r\n") + "\r\n"
    // BOM so Excel reads UTF-8 category names and notes correctly.
    var data = Data([0xEF, 0xBB, 0xBF])
    data.append(Data(text.utf8))
    return CSVExport(data: data, rowCount: dataRows.count)
}

/// Header plus the two most recent rows in range, formatted exactly as the file will be.
func csvPreviewLines(rows: [ExportRow], config: ExportConfig) -> [String] {
    let recent = Array(rows.sorted { $0.start > $1.start }.prefix(2))
    let header = csvHeader(config).joined(separator: ",")
    let body = csvRows(recent, config: config).map { $0.map(csvField).joined(separator: ",") }
    return [header] + body
}

func estimatedExportBytes(rowCount: Int, config: ExportConfig) -> Int {
    let header = csvHeader(config).joined(separator: ",").utf8.count + 2
    return header + rowCount * 46
}

func formatBytes(_ bytes: Int) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
}
