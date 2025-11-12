//
//  TabView.swift
//  Focus
//
//  Created by Adam Ward on 10/11/2025.
//

import SwiftUI

struct TabNavView: View {
    var body: some View {
        TabView {
            Tab("", systemImage: "tree") {
                TimerView()
            }
            Tab("", systemImage: "chart.pie") {
                StatsView()
            }
            Tab("", systemImage: "gearshape") {
                SettingsView()
            }
        }
    }
}

#Preview {
    TabNavView().modelContainer(for: [Session.self, TimerState.self, Settings.self, Tag.self])
}
