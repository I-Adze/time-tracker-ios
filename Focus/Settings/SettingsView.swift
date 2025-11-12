//
//  SettingsView.swift
//  Focus
//
//  Created by Adam Ward on 11/11/2025.
//

import SwiftData
import SwiftUI

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            Form {
                Section(content: {
                    HStack {
                        NavigationLink(destination: TagListView()) {
                            Image(systemName: "tag")
                            Text("Tags")
                        }
                    }
                })
            }.navigationTitle(Text("Settings"))
        }

    }
}
