//
//  FocusTests.swift
//  FocusTests
//
//  Created by Adam Ward on 09/11/2025.
//

import Foundation
import SwiftData
import Testing
@testable import Focus

@MainActor
struct ImportTests {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!
        return c
    }()

    func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
    }

    func makeContext() throws -> ModelContext {
        let schema = Schema([Session.self, TimerState.self, Settings.self, Tag.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    let forestHeader = "Start Time,End Time,Tag,Note,Tree Type,Is Success,Title"

    // MARK: CSV

    @Test func csvHandlesQuotesCommasAndNewlines() {
        let rows = parseCSV("a,\"b, c\",\"say \"\"hi\"\"\"\r\n\"line\none\",x,\r\n\r\n")
        #expect(rows == [["a", "b, c", "say \"hi\""], ["line\none", "x", ""]])
    }

    @Test func csvSkipsLeadingBOM() {
        #expect(parseCSV("\u{FEFF}date,start\n1,2") == [["date", "start"], ["1", "2"]])
    }

    // MARK: Forest

    @Test func forestReadsSessionsWithEitherOffset() throws {
        let text = """
        \(forestHeader)
        2021-08-28T22:48:44.974+0100,2021-08-28T23:02:04.800+0100,Unset,,Cedar,True,
        2021-12-01T09:00:00.000+0000,2021-12-01T10:30:00.000+0000,Work,Deep work,Cedar,False,
        """
        let result = try parseForest(text)
        #expect(result.sessions.count == 2)
        #expect(result.skippedRows == 0)

        let first = result.sessions[0]
        #expect(first.start == date(2021, 8, 28, 22, 48, 44).addingTimeInterval(0.974))
        #expect(first.sourceTag == nil)
        #expect(first.treeType == "Cedar")

        let second = result.sessions[1]
        #expect(second.start == date(2021, 12, 1, 9))
        #expect(second.duration == 90 * 60)
        #expect(second.sourceTag == "Work")
        #expect(second.note == "Deep work")
    }

    @Test func forestCountsUnreadableRowsAsSkipped() throws {
        let text = """
        \(forestHeader)
        not a date,2021-08-28T23:02:04.800+0100,Work,,Cedar,True,
        2021-08-28T23:02:04.800+0100,2021-08-28T22:00:00.000+0100,Work,,Cedar,True,
        2021-08-28T21:00:00.000+0100,2021-08-28T22:00:00.000+0100,Work,,Cedar,True,
        """
        let result = try parseForest(text)
        #expect(result.sessions.count == 1)
        #expect(result.skippedRows == 2)
    }

    @Test func forestRejectsOtherFiles() {
        #expect(throws: ImportError.missingColumns(format: .forest, columns: ["Start Time", "End Time"])) {
            try parseForest("date,start,end,category\n")
        }
    }

    @Test func forestTagNamesLoseTheirNumberSuffix() {
        #expect(cleanForestTagName("Writing 14 2 3 11 10 5 12 8") == "Writing")
        #expect(cleanForestTagName("Board gaming") == "Board gaming")
        #expect(cleanForestTagName("Gym 2") == "Gym 2")
        #expect(cleanForestTagName("Unset") == nil)
        #expect(cleanForestTagName("  ") == nil)
    }

    // MARK: Native

    @Test func nativeRoundTripsTheAppsOwnExport() async throws {
        let rows = [
            ExportRow(start: date(2026, 11, 19, 13, 5), duration: 90 * 60, categoryID: UUID(), category: "Work", note: "Notes, with comma"),
            ExportRow(start: date(2026, 11, 19, 23, 30), duration: 75 * 60, categoryID: nil, category: "No category", note: ""),
        ]
        var config = ExportConfig()
        config.includeSeconds = true
        let export = try #require(await buildCSV(rows: rows, config: config))
        let text = String(decoding: export.data, as: UTF8.self)

        let result = try parseNative(text, calendar: calendar)
        #expect(result.sessions.count == 2)
        #expect(result.sessions[0].start == date(2026, 11, 19, 13, 5))
        #expect(result.sessions[0].duration == 90 * 60)
        #expect(result.sessions[0].sourceTag == "Work")
        #expect(result.sessions[0].note == "Notes, with comma")
        #expect(result.sessions[1].sourceTag == nil)
        #expect(result.sessions[1].end == date(2026, 11, 20, 0, 45))
    }

    @Test func exportWritesEachMomentWithItsOwnOffset() {
        let rows = [
            ExportRow(start: date(2026, 1, 15, 9), duration: 3600, categoryID: nil, category: "Work", note: ""),
            ExportRow(start: date(2026, 7, 15, 9, 0, 30), duration: 5400, categoryID: nil, category: "Work", note: ""),
        ]
        let config = ExportConfig()
        #expect(Array(csvHeader(config).suffix(2)) == ["start_iso", "end_iso"])
        let lines = csvRows(rows, config: config, calendar: calendar)
        #expect(Array(lines[0].suffix(2)) == ["2026-01-15T09:00:00Z", "2026-01-15T10:00:00Z"])
        #expect(Array(lines[1].suffix(2)) == ["2026-07-15T09:00:30+01:00", "2026-07-15T10:30:30+01:00"])
    }

    @Test func nativeImportIsExactInAnotherTimeZone() throws {
        let rows = [
            ExportRow(start: date(2026, 7, 15, 23, 30, 12), duration: 4000, categoryID: nil, category: "TV", note: ""),
            ExportRow(start: date(2026, 10, 25, 1, 30), duration: 1800, categoryID: nil, category: "Work", note: ""),
        ]
        let config = ExportConfig()
        let text = ([csvLine(csvHeader(config))] + csvRows(rows, config: config, calendar: calendar).map(csvLine))
            .joined(separator: "\r\n")

        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!
        let result = try parseNative(text, calendar: newYork)

        #expect(result.sessions.map(\.start) == rows.map(\.start))
        #expect(result.sessions.map(\.duration) == [4000, 1800])
        #expect(result.duplicatePrecision == 1)
    }

    @Test func nativeFilesWithoutOffsetsFallBackToWallClock() throws {
        let result = try parseNative("date,start,end,category\n2026-11-18,09:00,10:00,Work\n", calendar: calendar)
        #expect(result.sessions.first?.start == date(2026, 11, 18, 9))
        #expect(result.duplicatePrecision == 60)
    }

    @Test func nativeEndBeforeStartRollsToNextDay() throws {
        let result = try parseNative("date,start,end,duration,category\n2026-11-18,23:30,00:45,1h 15m,TV\n", calendar: calendar)
        #expect(result.sessions.first?.duration == TimeInterval(75 * 60))
    }

    @Test func nativeSecondsColumnWins() throws {
        let text = "date,start,end,duration,duration_seconds,category\n2026-11-18,09:00,10:00,1h 00m,3625,Work\n"
        #expect(try parseNative(text, calendar: calendar).sessions.first?.duration == 3625)
    }

    @Test func nativeDailyTotalsAreRejected() {
        #expect(throws: ImportError.dailyTotals) {
            try parseNative("date,category,duration,sessions\n2026-11-18,Work,2h 00m,3\n", calendar: calendar)
        }
    }

    // MARK: Matching

    @Test func defaultChoicesMatchNamesIgnoringCase() {
        let work = ImportTagOption(id: UUID(), name: "Work", colour: "blue", isArchived: false)
        let oldTV = ImportTagOption(id: UUID(), name: "TV", colour: "red", isArchived: true)
        let choices = defaultTagChoices(sourceTags: ["work", "tv", "Gaming", nil], existing: [work, oldTV])
        #expect(choices["work"] == .existing(work.id))
        #expect(choices["tv"] == .existing(oldTV.id))
        #expect(choices["Gaming"] == .create)
        #expect(choices[nil] == .noTag)
    }

    @Test func defaultChoicesIgnoreSurroundingWhitespace() {
        let coding = ImportTagOption(id: UUID(), name: "Coding ", colour: "teal", isArchived: false)
        let gym = ImportTagOption(id: UUID(), name: "  gym\n", colour: "brown", isArchived: false)
        let choices = defaultTagChoices(sourceTags: ["Coding", "Gym"], existing: [coding, gym])
        #expect(choices["Coding"] == .existing(coding.id))
        #expect(choices["Gym"] == .existing(gym.id))
    }

    @Test func duplicatesMatchToTheFormatsPrecision() {
        let session = ImportedSession(start: date(2026, 11, 1, 9, 12), duration: 60, sourceTag: nil, note: nil, treeType: nil)
        let existing = [date(2026, 11, 1, 9, 12, 34)]
        #expect(duplicateIDs(sessions: [session], existingStarts: existing, precision: 60) == [session.id])
        #expect(duplicateIDs(sessions: [session], existingStarts: existing, precision: 1).isEmpty)
    }

    // MARK: Apply

    @Test func applyCreatesTagsOnceAndSkipsWhatsLeftOut() async throws {
        let context = try makeContext()
        let work = Focus.Tag(name: "Work", colour: "blue")
        context.insert(work)
        try context.save()

        func session(_ hour: Int, _ tag: String?) -> ImportedSession {
            ImportedSession(start: date(2026, 11, 1, hour), duration: 3600, sourceTag: tag, note: "n\(hour)", treeType: "Cedar")
        }
        let sessions = [session(8, "Work"), session(9, "Gaming"), session(10, "Gaming"), session(11, "Snooker"), session(12, nil)]
        let choices: [String?: TagChoice] = ["Work": .existing(work.uuid), "Gaming": .create, "Snooker": .skip, nil: .noTag]

        let outcome = try await applyImport(sessions: sessions, choices: choices, container: context.container)
        #expect(outcome == ImportOutcome(sessions: 4, tags: 1))

        let saved = try context.fetch(FetchDescriptor<Session>(sortBy: [SortDescriptor(\.startDate)]))
        #expect(saved.map { $0.tag?.name } == ["Work", "Gaming", "Gaming", nil])
        #expect(saved[1].tag === saved[2].tag)
        #expect(saved[0].tag === work)
        #expect(saved.allSatisfy { $0.treeType == "Cedar" })
        #expect(saved[0].notes == "n8")

        let tags = try context.fetch(FetchDescriptor<Focus.Tag>())
        #expect(tags.count == 2)
        #expect(tags.first { $0.name == "Gaming" }?.colour != "blue")
    }

    @Test func applyLeavesTheCallersUnsavedChangesAlone() async throws {
        let context = try makeContext()
        let pending = Focus.Tag(name: "Unsaved", colour: "red")
        context.insert(pending)

        let imported = ImportedSession(start: date(2026, 11, 1, 8), duration: 3600, sourceTag: nil, note: nil, treeType: nil)
        _ = try await applyImport(sessions: [imported], choices: [nil: .noTag], container: context.container)

        #expect(context.hasChanges)
        #expect(try context.fetch(FetchDescriptor<Session>()).count == 1)
    }

    @Test func cancelledApplySavesNothing() async throws {
        let context = try makeContext()
        let sessions = (0..<10).map {
            ImportedSession(start: date(2026, 11, 1, $0), duration: 600, sourceTag: "Work", note: nil, treeType: nil)
        }
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await applyImport(sessions: sessions, choices: ["Work": .create], container: context.container)
        }
        #expect(try await task.value == nil)
        #expect(try context.fetch(FetchDescriptor<Session>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<Focus.Tag>()).isEmpty)
    }
}
