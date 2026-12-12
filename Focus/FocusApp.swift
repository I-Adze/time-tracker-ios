//
//  FocusApp.swift
//  Focus
//
//  Created by Adam Ward on 09/11/2025.
//

import SwiftUI

@main
struct FocusApp: App {
    var body: some Scene {
        WindowGroup {
            TabNavView()
                #if DEBUG
                .uiTestEnvironment()
                #endif
        }.modelContainer(for: [Session.self, TimerState.self, Settings.self, Tag.self])
    }
}
