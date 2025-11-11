//
//  SettingsView.swift
//  Focus
//
//  Created by Adam Ward on 11/11/2025.
//

import SwiftUI
import SwiftData

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("CONTENT"), content: {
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
