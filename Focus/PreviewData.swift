//
//  PreviewData.swift
//  Focus
//
//  Shared in-memory container + sample data for SwiftUI previews.
//  Registers the full model graph (Tag <-> Session <-> TimerState) so previews
//  of any single view don't crash on unresolved relationships.
//

import SwiftData
import SwiftUI

@MainActor
let previewContainer: ModelContainer = {
    let schema = Schema([Session.self, TimerState.self, Settings.self, Tag.self])
    // CloudKit off: once the app has the iCloud entitlement, the default would sync preview data.
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(for: schema, configurations: config)
    let context = container.mainContext

    let work = Tag(name: "Work", colour: "blue")
    let study = Tag(name: "Study", colour: "green")
    let rest = Tag(name: "Rest", colour: "red")
    context.insert(work)
    context.insert(study)
    context.insert(rest)

    // A few finished sessions across tags for the history/stats views.
    context.insert(Session(startDate: Date().addingTimeInterval(-3600), tag: work, duration: 1_500))
    context.insert(Session(startDate: Date().addingTimeInterval(-7200), tag: study, duration: 2_700))
    context.insert(Session(startDate: Date().addingTimeInterval(-86_400), tag: work, duration: 3_000))
    context.insert(Session(startDate: Date().addingTimeInterval(-90_000), tag: rest, duration: 600))

    return container
}()
