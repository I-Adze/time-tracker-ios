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
struct SessionDraftTests {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!
        return c
    }()

    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    func makeContext() throws -> ModelContext {
        let schema = Schema([Session.self, TimerState.self, Settings.self, Tag.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        return ModelContext(container)
    }

    // MARK: Duration and validity

    @Test func durationIsEndMinusStart() {
        let draft = SessionDraft(tag: nil, start: date(19, 13), end: date(19, 14, 30))
        #expect(draft.duration == 90 * 60)
        #expect(draft.isValid(now: date(20, 10)))
    }

    @Test func endBeforeStartIsInvalid() {
        let draft = SessionDraft(tag: nil, start: date(19, 14), end: date(19, 13))
        #expect(draft.endsBeforeStart)
        #expect(!draft.isValid(now: date(20, 10)))
        #expect(draft.daySplit(calendar: calendar).isEmpty)
    }

    @Test func endEqualToStartIsInvalid() {
        let draft = SessionDraft(tag: nil, start: date(19, 14), end: date(19, 14))
        #expect(!draft.isValid(now: date(20, 10)))
    }

    @Test func endInTheFutureIsInvalid() {
        let draft = SessionDraft(tag: nil, start: date(20, 9), end: date(20, 11))
        #expect(!draft.isValid(now: date(20, 10)))
    }

    @Test func lastHourRoundsEndDownToFiveMinutes() {
        let draft = SessionDraft.lastHour(tag: nil, now: date(20, 10, 23), calendar: calendar)
        #expect(draft.end == date(20, 10, 20))
        #expect(draft.start == date(20, 9, 20))
    }

    @Test func morningIsNineToTenOnThatDay() {
        let draft = SessionDraft.morning(of: date(18, 15), tag: nil, calendar: calendar)
        #expect(draft.start == date(18, 9))
        #expect(draft.end == date(18, 10))
    }

    // MARK: Day split

    @Test func sameDaySessionHasOnePart() {
        let parts = SessionDraft(tag: nil, start: date(19, 13), end: date(19, 15)).daySplit(calendar: calendar)
        #expect(parts.count == 1)
        #expect(parts[0].seconds == 2 * 3600)
    }

    @Test func overnightSessionSplitsAtMidnight() {
        let parts = SessionDraft(tag: nil, start: date(19, 22, 30), end: date(20, 1, 15)).daySplit(calendar: calendar)
        #expect(parts.count == 2)
        #expect(parts[0].day == date(19, 0))
        #expect(parts[0].seconds == 90 * 60)
        #expect(parts[1].day == date(20, 0))
        #expect(parts[1].seconds == 75 * 60)
    }

    @Test func sessionAcrossTwoMidnightsHasThreeParts() {
        let parts = SessionDraft(tag: nil, start: date(18, 23), end: date(20, 2)).daySplit(calendar: calendar)
        #expect(parts.map(\.seconds) == [3600, 24 * 3600, 2 * 3600])
    }

    @Test func sessionEndingAtMidnightStaysOnOneDay() {
        let parts = SessionDraft(tag: nil, start: date(19, 22), end: date(20, 0)).daySplit(calendar: calendar)
        #expect(parts.count == 1)
    }

    // MARK: Overlap

    @Test func findsOverlappingSession() throws {
        let context = try makeContext()
        let work = Session(startDate: date(19, 14), tag: nil, duration: 90 * 60)
        context.insert(work)
        let draft = SessionDraft(tag: nil, start: date(19, 13), end: date(19, 15))
        #expect(draft.overlapping(in: [work], now: date(20, 10)) === work)
    }

    @Test func touchingSessionsDoNotOverlap() throws {
        let context = try makeContext()
        let work = Session(startDate: date(19, 14), tag: nil, duration: 90 * 60)
        context.insert(work)
        let draft = SessionDraft(tag: nil, start: date(19, 13), end: date(19, 14))
        #expect(draft.overlapping(in: [work], now: date(20, 10)) == nil)
    }

    @Test func editedSessionIsNotItsOwnOverlap() throws {
        let context = try makeContext()
        let session = Session(startDate: date(19, 14), tag: nil, duration: 3600)
        context.insert(session)
        try context.save()
        let draft = SessionDraft(session: session)
        #expect(draft.overlapping(in: [session], excluding: session, now: date(20, 10)) == nil)
    }

    @Test func runningSessionCountsUntilNow() throws {
        let context = try makeContext()
        let running = Session(startDate: date(20, 9), tag: nil)
        context.insert(TimerState(session: running))
        let draft = SessionDraft(tag: nil, start: date(20, 9, 30), end: date(20, 9, 45))
        #expect(draft.overlapping(in: [running], now: date(20, 10)) === running)
    }

    // MARK: Apply

    @Test func applyWritesFieldsAndDropsBlankNotes() throws {
        let context = try makeContext()
        let session = Session(startDate: date(19, 9), tag: nil, duration: 60)
        context.insert(session)
        var draft = SessionDraft(session: session)
        draft.start = date(19, 22, 30)
        draft.end = date(20, 1, 15)
        draft.notes = "   "
        draft.apply(to: session)
        #expect(session.startDate == date(19, 22, 30))
        #expect(session.duration == 165 * 60)
        #expect(session.notes == nil)

        draft.notes = "  Chapter 4  "
        draft.apply(to: session)
        #expect(session.notes == "Chapter 4")
    }
}

// MARK: - Import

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
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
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

@MainActor
struct SessionHistoryTests {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!
        return c
    }()

    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    func makeContext() throws -> ModelContext {
        let schema = Schema([Session.self, TimerState.self, Settings.self, Tag.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        return ModelContext(container)
    }

    func session(_ context: ModelContext, _ start: Date, minutes: Double, tag: Focus.Tag? = nil, notes: String? = nil) -> Session {
        let s = Session(startDate: start, tag: tag, duration: minutes * 60)
        s.notes = notes
        context.insert(s)
        return s
    }

    @Test func groupsNewestDayFirstAndNewestRowFirst() throws {
        let context = try makeContext()
        let a = session(context, date(18, 9), minutes: 60)
        let b = session(context, date(19, 14), minutes: 30)
        let c = session(context, date(19, 9), minutes: 45)
        let days = historyDays([a, b, c], now: date(22, 12), calendar: calendar)
        #expect(days.map(\.day) == [date(19, 0), date(18, 0)])
        #expect(days[0].rows.map(\.session.startDate) == [date(19, 14), date(19, 9)])
        #expect(days[0].total == 75 * 60)
        #expect(days[0].rows[0].subtitle(calendar: calendar) == "14:00 – 14:30")
    }

    @Test func overnightSessionAppearsOnBothDays() throws {
        let context = try makeContext()
        let s = session(context, date(18, 22, 40), minutes: 135)
        let days = historyDays([s], now: date(22, 12), calendar: calendar)
        #expect(days.count == 2)
        let thu = days[0], wed = days[1]
        #expect(wed.total == 80 * 60)
        #expect(thu.total == 55 * 60)
        #expect(wed.rows[0].subtitle(calendar: calendar) == "22:40 – 00:55 next day · 2h 15m in all")
        #expect(thu.rows[0].subtitle(calendar: calendar) == "Continued from Wed 22:40 · ends 00:55")
    }

    @Test func continuationSortsBelowThatDaysLaterSessions() throws {
        let context = try makeContext()
        let overnight = session(context, date(18, 23), minutes: 120)
        let morning = session(context, date(19, 9), minutes: 60)
        let thu = historyDays([overnight, morning], now: date(22, 12), calendar: calendar)[0]
        #expect(thu.rows.map(\.isContinuation) == [false, true])
    }

    @Test func sessionOverThreeDaysNamesTheEndDay() throws {
        let context = try makeContext()
        let s = session(context, date(18, 22), minutes: 27 * 60)
        let days = historyDays([s], now: date(22, 12), calendar: calendar)
        #expect(days.count == 3)
        #expect(days.map(\.total) == [3600, 24 * 3600, 2 * 3600])
        #expect(days[2].rows[0].subtitle(calendar: calendar) == "22:00 – Fri 01:00 · 27h 00m in all")
        #expect(days[1].rows[0].subtitle(calendar: calendar) == "Continued from Wed 22:00 · ends Fri 01:00")
    }

    @Test func runningSessionCountsUntilNow() throws {
        let context = try makeContext()
        let s = session(context, date(22, 9, 14), minutes: 0)
        let timer = TimerState(session: s)
        context.insert(timer)
        s.timerState = timer
        let days = historyDays([s], now: date(22, 10, 21), calendar: calendar)
        #expect(days[0].rows[0].isLive)
        #expect(days[0].total == 67 * 60)
        #expect(days[0].rows[0].subtitle(calendar: calendar) == "09:14 – now")
    }

    @Test func noteFollowsTheTimes() throws {
        let context = try makeContext()
        let s = session(context, date(19, 12, 30), minutes: 40, notes: "Lunch walk")
        let row = historyDays([s], now: date(22, 12), calendar: calendar)[0].rows[0]
        #expect(row.subtitle(calendar: calendar) == "12:30 – 13:10 · Lunch walk")
    }

    @Test func filtersByTagAndNotes() throws {
        let context = try makeContext()
        let work = Focus.Tag(name: "Work", colour: "blue")
        let study = Focus.Tag(name: "Study", colour: "green")
        context.insert(work); context.insert(study)
        let a = session(context, date(19, 9), minutes: 60, tag: work, notes: "Quarterly report")
        let b = session(context, date(19, 11), minutes: 60, tag: study, notes: "Chapter 4")
        let c = session(context, date(19, 13), minutes: 60, tag: work)
        let all = [a, b, c]
        #expect(filterSessions(all, tag: nil, search: "").count == 3)
        #expect(filterSessions(all, tag: work.persistentModelID, search: "").map(\.startDate) == [a.startDate, c.startDate])
        #expect(filterSessions(all, tag: nil, search: "chapter").map(\.startDate) == [b.startDate])
        #expect(filterSessions(all, tag: study.persistentModelID, search: "report").isEmpty)
    }
}

/// Data saved before AppStore existed must still be found and read unchanged. The real
/// upgrade (the app's own store opened by a build with AppStore) is checked by hand on the
/// simulator, as these tests can't safely open that store.
@MainActor
struct StoreUpgradeTests {
    /// Every stored field, in a form that can be compared before and after.
    struct Snapshot: Equatable {
        struct SessionRow: Equatable {
            let start: Date
            let duration: TimeInterval
            let notes: String?
            let treeType: String?
            let tagUUID: UUID?
            let isRunning: Bool
        }
        struct TagRow: Equatable {
            let uuid: UUID
            let name: String
            let colour: String
            let archivedAt: Date?
            let sessionStarts: [Date]
        }
        let sessions: [SessionRow]
        let tags: [TagRow]
        let runningSessionStarts: [Date?]
        let settingsCount: Int

        init(_ context: ModelContext) throws {
            sessions = try context.fetch(FetchDescriptor<Session>()).map {
                SessionRow(
                    start: $0.startDate, duration: $0.duration, notes: $0.notes, treeType: $0.treeType,
                    tagUUID: $0.tag?.uuid, isRunning: $0.timerState != nil
                )
            }
            .sorted { $0.start < $1.start }
            tags = try context.fetch(FetchDescriptor<Focus.Tag>()).map {
                TagRow(
                    uuid: $0.uuid, name: $0.name, colour: $0.colour, archivedAt: $0.archivedAt,
                    sessionStarts: ($0.sessions ?? []).map(\.startDate).sorted()
                )
            }
            .sorted { $0.name < $1.name }
            runningSessionStarts = try context.fetch(FetchDescriptor<TimerState>()).map { $0.session?.startDate }
            settingsCount = try context.fetchCount(FetchDescriptor<Settings>())
        }
    }

    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!
        return c
    }()

    /// Midnight at the start of Tue 17 Nov 2026, London time.
    var base: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 17))! }

    func hours(_ n: Double) -> Date { base.addingTimeInterval(n * 3600) }

    /// Fills a store the way the app did before AppStore: `.modelContainer(for:)` with the
    /// four models and a plain configuration, here pointed at a temporary file. CloudKit is
    /// off so test data never reaches the simulator's iCloud account.
    func writeCurrentFormat(to url: URL) throws -> Snapshot {
        let container = try ModelContainer(
            for: Schema([Session.self, TimerState.self, Settings.self, Focus.Tag.self]),
            configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)

        let work = Focus.Tag(name: "Work", colour: "blue")
        let study = Focus.Tag(name: "Study", colour: "green")
        let old = Focus.Tag(name: "Old project", colour: "slate")
        old.archivedAt = hours(-24)
        // Stands in for a tag created by CSV import, which uses one of the custom colours.
        let imported = Focus.Tag(name: "Reading", colour: "coral")
        [work, study, old, imported].forEach(context.insert)

        context.insert(Session(startDate: hours(0), tag: work, duration: 90 * 60))
        let noted = Session(startDate: hours(3), tag: study, duration: 45 * 60)
        noted.notes = "Chapter 4"
        context.insert(noted)
        context.insert(Session(startDate: hours(5), tag: nil, duration: 20 * 60))
        context.insert(Session(startDate: hours(-20), tag: old, duration: 60 * 60))
        // Crosses midnight: 23:00 on the 17th to 01:00 on the 18th.
        context.insert(Session(startDate: hours(23), tag: work, duration: 2 * 3600))
        let fromImport = Session(startDate: hours(30), tag: imported, duration: 25 * 60)
        fromImport.treeType = "Cedar"
        context.insert(fromImport)
        context.insert(TimerState(session: Session(startDate: hours(48), tag: work)))
        context.insert(Settings())

        try context.save()
        return try Snapshot(context)
    }

    /// Data written with the old setup reads back unchanged through `AppStore.makeContainer`.
    ///
    /// Both sides use a temporary file, so this proves the schema is unchanged and that
    /// `makeContainer` uses the configuration it's given. It doesn't open the app's real
    /// store: the test below covers which file that is, and opening it from a test would
    /// touch the simulator's own data.
    @Test func dataWrittenTheOldWayReadsBackUnchanged() throws {
        let folder = URL.temporaryDirectory.appending(path: "StoreUpgradeTests-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "default.store")

        let before = try writeCurrentFormat(to: url)
        let after = try Snapshot(ModelContext(AppStore.makeContainer(configuration: ModelConfiguration(url: url, cloudKitDatabase: .none))))

        // Guards against a setup that quietly saved nothing, or a midnight case that isn't one.
        #expect(before.sessions.count == 7)
        #expect(before.tags.count == 4)
        #expect(before.runningSessionStarts == [hours(48)])
        #expect(before.settingsCount == 1)
        let overnight = try #require(before.sessions.first { $0.start == hours(23) })
        #expect(!calendar.isDate(overnight.start, inSameDayAs: overnight.start.addingTimeInterval(overnight.duration)))
        #expect(after == before)
    }

    /// AppStore must open the same store, in the same way, as the old `.modelContainer(for:)`,
    /// which built `ModelConfiguration(isStoredInMemoryOnly: false)`. Fails if the default
    /// gains a different file, name, App Group or CloudKit container, or stops saving to disk.
    @Test func appStoreDefaultMatchesTheOldSetup() {
        let old = ModelConfiguration(isStoredInMemoryOnly: false)
        let new = AppStore.defaultConfiguration
        #expect(new.url == old.url)
        #expect(new.name == old.name)
        #expect(new.isStoredInMemoryOnly == old.isStoredInMemoryOnly)
        #expect(new.allowsSave == old.allowsSave)
        #expect(new.groupAppContainerIdentifier == old.groupAppContainerIdentifier)
        #expect(new.cloudKitContainerIdentifier == old.cloudKitContainerIdentifier)
    }
}

@MainActor
struct SessionTimerTests {
    @Test func stopSavesTheRunningSessionWithItsLength() throws {
        let container = try ModelContainer(
            for: Schema([Session.self, TimerState.self, Settings.self, Focus.Tag.self]),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let work = Focus.Tag(name: "Work", colour: "blue")
        context.insert(work)
        let start = Date(timeIntervalSince1970: 1_795_000_000)
        context.insert(TimerState(session: Session(startDate: start, tag: work)))
        try context.save()

        SessionTimer.stop(in: context, at: start.addingTimeInterval(30 * 60))

        #expect(try context.fetchCount(FetchDescriptor<TimerState>()) == 0)
        let sessions = try context.fetch(FetchDescriptor<Session>())
        #expect(sessions.count == 1)
        let thirtyMinutes: TimeInterval = 30 * 60
        #expect(sessions.first?.duration == thirtyMinutes)
        #expect(sessions.first?.tag?.uuid == work.uuid)
        #expect(!context.hasChanges, "The stop should already be saved")
    }

    @Test func stopWithNoTimerRunningChangesNothing() throws {
        let container = try ModelContainer(
            for: Schema([Session.self, TimerState.self, Settings.self, Focus.Tag.self]),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let start = Date(timeIntervalSince1970: 1_795_000_000)
        context.insert(Session(startDate: start, tag: nil, duration: 600))
        try context.save()

        SessionTimer.stop(in: context, at: start.addingTimeInterval(3600))

        #expect(try context.fetch(FetchDescriptor<Session>()).map(\.duration) == [600])
    }
}
