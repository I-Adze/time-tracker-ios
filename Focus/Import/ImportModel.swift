//
//  ImportModel.swift
//  Focus
//
//  Reads CSVs of tracked time (this app's own export, or Forest's "Plants of …"
//  export) into plain values, works out how tags line up, then writes sessions.
//  Everything but `applyImport` is free of SwiftData so it can be tested directly.
//

import Foundation
import SwiftData

// MARK: - CSV

/// RFC 4180-style parsing: quoted fields, doubled quotes, CRLF or LF, a leading
/// BOM, and blank lines skipped.
func parseCSV(_ text: String) -> [[String]] {
    var rows: [[String]] = []
    var row: [String] = []
    var field = ""
    var inQuotes = false
    var scalars = text.unicodeScalars.makeIterator()
    var pending: Unicode.Scalar?
    var atStart = true

    func endField() {
        row.append(field)
        field = ""
    }
    func endRow() {
        endField()
        if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
        row = []
    }

    while let c = pending ?? scalars.next() {
        pending = nil
        defer { atStart = false }
        if atStart && c == "\u{FEFF}" { continue }

        if inQuotes {
            if c == "\"" {
                let next = scalars.next()
                if next == "\"" {
                    field.unicodeScalars.append("\"")
                } else {
                    inQuotes = false
                    pending = next
                }
            } else {
                field.unicodeScalars.append(c)
            }
            continue
        }

        switch c {
        case "\"":
            inQuotes = true
        case ",":
            endField()
        case "\r":
            let next = scalars.next()
            if next != "\n" { pending = next }
            endRow()
        case "\n":
            endRow()
        default:
            field.unicodeScalars.append(c)
        }
    }
    if !field.isEmpty || !row.isEmpty { endRow() }
    return rows
}

/// Column lookup by header name, ignoring case and surrounding spaces.
private struct CSVColumns {
    private let indexes: [String: Int]

    init(header: [String]) {
        var indexes: [String: Int] = [:]
        for (index, name) in header.enumerated() {
            let key = name.trimmingCharacters(in: .whitespaces).lowercased()
            if indexes[key] == nil { indexes[key] = index }
        }
        self.indexes = indexes
    }

    func has(_ name: String) -> Bool { indexes[name.lowercased()] != nil }

    func missing(_ names: [String]) -> [String] { names.filter { !has($0) } }

    func value(_ name: String, in fields: [String]) -> String? {
        guard let index = indexes[name.lowercased()], index < fields.count else { return nil }
        return fields[index]
    }
}

// MARK: - Formats and results

enum ImportFormat: String, CaseIterable, Identifiable {
    case native, forest

    var id: String { rawValue }

    var title: String {
        switch self {
        case .native: return "This app"
        case .forest: return "Forest"
        }
    }

    var detail: String {
        switch self {
        case .native: return "A file you exported here"
        case .forest: return "Plants of … .csv"
        }
    }

    var systemImage: String {
        switch self {
        case .native: return "tablecells"
        case .forest: return "tree"
        }
    }

    func parse(_ text: String, calendar: Calendar = .current) throws -> ImportParseResult {
        switch self {
        case .native: return try parseNative(text, calendar: calendar)
        case .forest: return try parseForest(text)
        }
    }
}

/// One session read from a file, before tags are resolved.
struct ImportedSession: Identifiable {
    let id = UUID()
    let start: Date
    let duration: TimeInterval
    /// nil when the file says the session had no tag.
    let sourceTag: String?
    let note: String?
    let treeType: String?

    var end: Date { start.addingTimeInterval(duration) }
}

struct ImportParseResult {
    /// Oldest first.
    let sessions: [ImportedSession]
    /// Rows that couldn't be read: bad dates, or an end at or before the start.
    let skippedRows: Int
    /// How closely start times must agree to count as already tracked: to the second
    /// when the file has exact times, to the minute when it only has `HH:mm`.
    let duplicatePrecision: TimeInterval
}

enum ImportError: Error, Equatable, LocalizedError {
    case empty
    case missingColumns(format: ImportFormat, columns: [String])
    case dailyTotals

    var errorDescription: String? {
        switch self {
        case .empty:
            return "This file has no sessions in it."
        case let .missingColumns(format, columns):
            let list = columns.joined(separator: ", ")
            let source = format == .forest ? "a Forest export" : "an export from this app"
            return "This doesn't look like \(source). It's missing the \(list) column\(columns.count == 1 ? "" : "s")."
        case .dailyTotals:
            return "This file has daily totals, not sessions. Export again with one row per session, then import that file."
        }
    }
}

private func finish(_ sessions: [ImportedSession], skipped: Int, precision: TimeInterval) throws -> ImportParseResult {
    if sessions.isEmpty && skipped == 0 { throw ImportError.empty }
    return ImportParseResult(
        sessions: sessions.sorted { $0.start < $1.start },
        skippedRows: skipped,
        duplicatePrecision: precision
    )
}

private func nonEmpty(_ value: String?) -> String? {
    let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return trimmed.isEmpty ? nil : trimmed
}

// MARK: - Forest

private let forestTimestampFormatters: [DateFormatter] = [
    "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
    "yyyy-MM-dd'T'HH:mm:ssZ",
    "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
    "yyyy-MM-dd'T'HH:mm:ssXXXXX",
].map { format in
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = format
    return formatter
}

func parseForestTimestamp(_ value: String) -> Date? {
    let trimmed = value.trimmingCharacters(in: .whitespaces)
    for formatter in forestTimestampFormatters {
        if let date = formatter.date(from: trimmed) { return date }
    }
    return nil
}

/// Forest appends a long run of numbers to custom tag names ("Writing 14 2 3 11 …").
/// A trailing run of three or more is stripped, so a real name like "Gym 2" survives.
func cleanForestTagName(_ raw: String) -> String? {
    var name = raw.trimmingCharacters(in: .whitespaces)
    if let range = name.range(of: #"(\s+\d+){3,}$"#, options: .regularExpression) {
        name.removeSubrange(range)
    }
    name = name.trimmingCharacters(in: .whitespaces)
    if name.isEmpty || name.caseInsensitiveCompare("Unset") == .orderedSame { return nil }
    return name
}

func parseForest(_ text: String) throws -> ImportParseResult {
    let table = parseCSV(text)
    guard let header = table.first else { throw ImportError.empty }
    let columns = CSVColumns(header: header)
    let missing = columns.missing(["Start Time", "End Time"])
    guard missing.isEmpty else { throw ImportError.missingColumns(format: .forest, columns: missing) }

    var sessions: [ImportedSession] = []
    var skipped = 0
    for fields in table.dropFirst() {
        guard
            let start = columns.value("Start Time", in: fields).flatMap(parseForestTimestamp),
            let end = columns.value("End Time", in: fields).flatMap(parseForestTimestamp),
            end > start
        else {
            skipped += 1
            continue
        }
        // Failed sessions ("Is Success" false) are kept: the time was still spent.
        sessions.append(
            ImportedSession(
                start: start,
                duration: end.timeIntervalSince(start),
                sourceTag: columns.value("Tag", in: fields).flatMap(cleanForestTagName),
                note: nonEmpty(columns.value("Note", in: fields)),
                treeType: nonEmpty(columns.value("Tree Type", in: fields))
            )
        )
    }
    return try finish(sessions, skipped: skipped, precision: 1)
}

// MARK: - Native

/// The label the export writes for untagged sessions (see `ExportView.rowsInRange`).
let nativeNoCategoryLabel = "No category"

func parseNative(_ text: String, calendar: Calendar = .current) throws -> ImportParseResult {
    let table = parseCSV(text)
    guard let header = table.first else { throw ImportError.empty }
    let columns = CSVColumns(header: header)

    // "Day and category" exports have totals, not start and end times.
    if columns.has("sessions") && !columns.has("start") { throw ImportError.dailyTotals }
    let missing = columns.missing(["date", "start", "end", "category"])
    guard missing.isEmpty else { throw ImportError.missingColumns(format: .native, columns: missing) }

    let iso = DateFormatter()
    iso.locale = Locale(identifier: "en_US_POSIX")
    iso.calendar = calendar
    iso.timeZone = calendar.timeZone
    iso.dateFormat = "yyyy-MM-dd"
    // Matches ExportDateFormat.locale, which uses the device's own settings.
    let localeShort = DateFormatter()
    localeShort.calendar = calendar
    localeShort.timeZone = calendar.timeZone
    localeShort.dateStyle = .short

    func day(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        return iso.date(from: trimmed) ?? localeShort.date(from: trimmed)
    }

    // start_iso / end_iso carry the UTC offset, so they're exact in any time zone.
    // Files from before those columns existed fall back to date + HH:mm.
    let exact = ISO8601DateFormatter()
    exact.formatOptions = [.withInternetDateTime]
    let exactFractional = ISO8601DateFormatter()
    exactFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    func moment(_ column: String, in fields: [String]) -> Date? {
        guard let value = nonEmpty(columns.value(column, in: fields)) else { return nil }
        return exact.date(from: value) ?? exactFractional.date(from: value)
    }

    func time(_ value: String, on day: Date) -> Date? {
        let parts = value.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count >= 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute)
        else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    var sessions: [ImportedSession] = []
    var skipped = 0
    var allExact = true
    for fields in table.dropFirst() {
        let seconds = columns.value("duration_seconds", in: fields)
            .flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }

        if let start = moment("start_iso", in: fields), let end = moment("end_iso", in: fields) {
            let duration = seconds ?? end.timeIntervalSince(start)
            guard duration > 0 else {
                skipped += 1
                continue
            }
            sessions.append(nativeSession(start: start, duration: duration, fields: fields, columns: columns))
            continue
        }
        allExact = false

        guard
            let date = columns.value("date", in: fields).flatMap(day),
            let startText = columns.value("start", in: fields),
            let endText = columns.value("end", in: fields),
            let start = time(startText, on: date),
            var end = time(endText, on: date)
        else {
            skipped += 1
            continue
        }
        // The export writes a midnight-crossing session's end on the next day.
        if end <= start { end = calendar.date(byAdding: .day, value: 1, to: end) ?? end }

        let duration = seconds ?? end.timeIntervalSince(start)
        guard duration > 0 else {
            skipped += 1
            continue
        }
        sessions.append(nativeSession(start: start, duration: duration, fields: fields, columns: columns))
    }
    return try finish(sessions, skipped: skipped, precision: allExact ? 1 : 60)
}

private func nativeSession(start: Date, duration: TimeInterval, fields: [String], columns: CSVColumns) -> ImportedSession {
    let category = nonEmpty(columns.value("category", in: fields))
    return ImportedSession(
        start: start,
        duration: duration,
        sourceTag: category == nativeNoCategoryLabel ? nil : category,
        note: nonEmpty(columns.value("note", in: fields)),
        treeType: nil
    )
}

// MARK: - Tag matching

/// What a tag in the file becomes in the app.
enum TagChoice: Hashable {
    case existing(UUID)
    case create
    case noTag
    case skip
}

/// One distinct tag in the file. `name` is nil for untagged sessions.
struct SourceTagSummary: Identifiable {
    let name: String?
    let sessions: Int
    let seconds: TimeInterval

    var id: String { name ?? "" }
}

/// Most-used first, untagged last.
func sourceTagSummaries(_ sessions: [ImportedSession]) -> [SourceTagSummary] {
    var totals: [String?: (sessions: Int, seconds: TimeInterval)] = [:]
    for session in sessions {
        var entry = totals[session.sourceTag] ?? (0, 0)
        entry.sessions += 1
        entry.seconds += session.duration
        totals[session.sourceTag] = entry
    }
    return totals
        .map { SourceTagSummary(name: $0.key, sessions: $0.value.sessions, seconds: $0.value.seconds) }
        .sorted { a, b in
            if (a.name == nil) != (b.name == nil) { return a.name != nil }
            if a.sessions != b.sessions { return a.sessions > b.sessions }
            return (a.name ?? "") < (b.name ?? "")
        }
}

/// Plain facts about an existing tag, for matching.
struct ImportTagOption: Identifiable {
    let id: UUID
    let name: String
    let colour: String
    let isArchived: Bool
}

/// How tag names are compared: case and surrounding whitespace don't count.
func tagMatchKey(_ name: String) -> String {
    name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
}

/// Match by name (see `tagMatchKey`), including archived tags; otherwise create.
func defaultTagChoices(sourceTags: [String?], existing: [ImportTagOption]) -> [String?: TagChoice] {
    var byName: [String: UUID] = [:]
    // Prefer an active tag when an archived one shares its name.
    for tag in existing.sorted(by: { !$0.isArchived && $1.isArchived }) where byName[tagMatchKey(tag.name)] == nil {
        byName[tagMatchKey(tag.name)] = tag.id
    }
    var choices: [String?: TagChoice] = [:]
    for source in sourceTags {
        guard let name = source else {
            choices[source] = TagChoice.noTag
            continue
        }
        choices[source] = byName[tagMatchKey(name)].map(TagChoice.existing) ?? .create
    }
    return choices
}

// MARK: - Duplicates

/// Sessions starting at the same moment as one already tracked, to the format's precision.
func duplicateIDs(
    sessions: [ImportedSession],
    existingStarts: [Date],
    precision: TimeInterval
) -> Set<UUID> {
    func key(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 / precision).rounded(.down))
    }
    let existing = Set(existingStarts.map(key))
    return Set(sessions.filter { existing.contains(key($0.start)) }.map(\.id))
}

// MARK: - Apply

struct ImportOutcome: Equatable {
    let sessions: Int
    let tags: Int
}

/// Colours for tags an import will create, keyed by lowercased name. Unused colours
/// are handed out first, in the order given, so the review screen can show the
/// same colours the import will use.
func newTagColours(for names: [String], existingColours: [String]) -> [String: String] {
    let used = Set(existingColours)
    var palette = tagColours.map(\.name).filter { !used.contains($0) }
    if palette.isEmpty { palette = tagColours.map(\.name) }
    var result: [String: String] = [:]
    for name in names where result[tagMatchKey(name)] == nil {
        result[tagMatchKey(name)] = palette[result.count % palette.count]
    }
    return result
}

/// Writes the sessions, creating any tags marked `.create`. Sessions whose tag is
/// `.skip` are dropped. Saves once at the end, and returns nil if cancelled first.
///
/// Works in a private context on `container` with autosave off, so nothing is
/// persisted until the final save, and a cancel or failure leaves the app's own
/// context (and any unsaved changes in it) untouched.
@MainActor
func applyImport(
    sessions: [ImportedSession],
    choices: [String?: TagChoice],
    container: ModelContainer,
    onProgress: (Int, Int) -> Void = { _, _ in }
) async throws -> ImportOutcome? {
    let context = ModelContext(container)
    context.autosaveEnabled = false
    let existingTags = try context.fetch(FetchDescriptor<Tag>())
    let tagsByID = Dictionary(existingTags.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
    let kept = sessions.filter { choices[$0.sourceTag] != .skip }

    // Same order as the review screen, so colours match what was previewed.
    let newNames = sourceTagSummaries(kept).compactMap { summary -> String? in
        guard let name = summary.name, choices[name] == .create else { return nil }
        return name
    }
    let colours = newTagColours(for: newNames, existingColours: existingTags.map(\.colour))
    var created: [String: Tag] = [:]
    for name in newNames where created[tagMatchKey(name)] == nil {
        let tag = Tag(name: name, colour: colours[tagMatchKey(name)] ?? "gray")
        context.insert(tag)
        created[tagMatchKey(name)] = tag
    }

    func resolve(_ source: String?) -> Tag? {
        switch choices[source] ?? .noTag {
        case .existing(let id): return tagsByID[id]
        case .create: return source.flatMap { created[tagMatchKey($0)] }
        case .noTag, .skip: return nil
        }
    }

    for (index, imported) in kept.enumerated() {
        // The private context is simply dropped, so nothing inserted so far is kept.
        if Task.isCancelled { return nil }
        let session = Session(startDate: imported.start, tag: resolve(imported.sourceTag), duration: imported.duration)
        session.notes = imported.note
        session.treeType = imported.treeType
        context.insert(session)
        if index % 200 == 0 {
            onProgress(index + 1, kept.count)
            await Task.yield()
        }
    }
    try context.save()
    onProgress(kept.count, kept.count)
    return ImportOutcome(sessions: kept.count, tags: created.count)
}
