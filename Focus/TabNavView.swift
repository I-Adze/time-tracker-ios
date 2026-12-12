//
//  TabView.swift
//  Focus
//
//  Created by Adam Ward on 10/11/2025.
//

import SwiftUI

enum AppTab: Hashable {
    case timer, stats, settings
}

struct TabNavView: View {
    @Environment(\.modelContext) private var context
    @State private var selection: AppTab = .timer

    var body: some View {
        TabView(selection: $selection) {
            Tab("Timer", systemImage: "timer", value: AppTab.timer) {
                TimerView(onOpenStats: { selection = .stats })
            }
            Tab("Stats", systemImage: "chart.bar.fill", value: AppTab.stats) {
                StatsView()
            }
            Tab("Settings", systemImage: "gearshape.fill", value: AppTab.settings) {
                SettingsView(onOpenStats: { selection = .stats })
            }
        }
        .task {
            #if DEBUG
            seedImportClashesIfRequested(context)
            #endif
            repairDuplicateTagUUIDs(context)
        }
    }
}

#Preview {
    TabNavView().modelContainer(previewContainer)
}
