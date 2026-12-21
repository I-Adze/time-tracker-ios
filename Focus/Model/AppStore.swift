//
//  AppStore.swift
//  Focus
//
//  The app's one model container. The SwiftUI scene and the Live Activity's Stop button both
//  use it, so a session stopped from the lock screen shows up in the app straight away.
//

import SwiftData

@MainActor
enum AppStore {
    static let container: ModelContainer = {
        #if DEBUG
        if let environment = UITestEnvironment.current {
            return environment.container
        }
        #endif
        do {
            return try makeContainer(configuration: defaultConfiguration)
        } catch {
            fatalError("Couldn't open the session store: \(error)")
        }
    }()

    /// Where the app's data lives. Before AppStore existed, `.modelContainer(for:)` opened the
    /// store with `ModelConfiguration(isStoredInMemoryOnly: false)`, so this must stay the same
    /// for existing data to carry over.
    nonisolated static var defaultConfiguration: ModelConfiguration { ModelConfiguration() }

    /// Opens the app's models in the store that `configuration` describes.
    static func makeContainer(configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(
            for: Schema([Session.self, TimerState.self, Settings.self, Tag.self]),
            configurations: configuration
        )
    }
}
