//
//  ImportClashSeed.swift
//  Focus
//
//  DEBUG only. Launch with `-seedImportClashes` to fill an empty store with tags
//  and sessions that collide with the Forest export in awkward ways, for
//  exercising the import wizard by hand. Every seeded session's note says which
//  edge case it covers.
//

#if DEBUG
import Foundation
import SwiftData

@MainActor
func seedImportClashesIfRequested(_ context: ModelContext) {
    guard ProcessInfo.processInfo.arguments.contains("-seedImportClashes") else { return }
    // Only seed an empty store, so relaunching with the flag doesn't double up.
    let existing = (try? context.fetchCount(FetchDescriptor<Session>())) ?? 0
    guard existing == 0 else { return }

    func tag(_ name: String, _ colour: String, archived: Bool = false) -> Tag {
        let tag = Tag(name: name, colour: colour)
        if archived { tag.archivedAt = Date(timeIntervalSince1970: 1_767_225_600) }
        context.insert(tag)
        return tag
    }

    // Tag matching
    let work = tag("Work", "blue")                      // exact match
    let gaming = tag("gaming", "red")                   // case differs from Forest's "Gaming"
    _ = tag("TV", "orange", archived: true)             // only match is archived
    let oldReading = tag("Reading", "yellow", archived: true)
    _ = tag("Reading", "green")                         // same name twice: active should win
    let coding = tag("Coding ", "teal")                 // trailing space: won't match "Coding"
    _ = tag("SNOOKER", "mint")                          // all caps
    _ = tag("Unset", "gray")                            // Forest's "Unset" means no tag, not this

    // Use up nearly every colour so tags created by the import have to reuse them.
    for (name, colour) in [
        ("Meditation", "cyan"), ("Music", "indigo"), ("Language", "purple"), ("Errands", "pink"),
        ("Admin", "brown"), ("Garden", "lime"), ("Hiking", "forest"), ("Budget", "olive"),
        ("Volunteering", "gold"), ("Family", "coral"), ("Date night", "rose"), ("Chess", "maroon"),
        ("Painting", "plum"), ("Yoga", "lavender"), ("Study", "navy"), ("Swimming", "sky"),
    ] {
        _ = tag(name, colour)
    }

    func session(_ start: String, minutes: Double, _ tag: Tag?, _ note: String) {
        guard let date = parseForestTimestamp(start) else { return }
        let session = Session(startDate: date, tag: tag, duration: minutes * 60)
        session.notes = note
        context.insert(session)
    }

    // Duplicates and near misses
    session("2026-09-10T16:34:18.480+0100", minutes: 133.4, work,
            "Exact duplicate of a Forest session: should show as Already tracked")
    session("2026-09-10T13:59:16.000+0100", minutes: 30, gaming,
            "Same start second as Forest's Work session, different tag and length: still flagged")
    session("2026-09-10T12:23:00.000+0100", minutes: 48, work,
            "Same minute as a Forest session, different second: not flagged, so the import overlaps it")
    session("2026-09-09T15:41:56.403+0100", minutes: 71, work,
            "One second after a Forest start: not flagged")
    session("2026-09-09T13:30:00.000+0100", minutes: 60, coding,
            "Overlaps the middle of a Forest Work session with a different start")
    session("2026-09-08T06:49:42.786+0100", minutes: 65, oldReading,
            "Duplicate whose tag is the archived Reading")
    session("2026-07-04T23:24:27.053+0100", minutes: 92, nil,
            "Untagged duplicate of a Forest session that crosses midnight")
    session("2026-11-20T09:00:00.000+0000", minutes: 90, work,
            "After the Forest file ends: unaffected by the import")

    try? context.save()
}
#endif
