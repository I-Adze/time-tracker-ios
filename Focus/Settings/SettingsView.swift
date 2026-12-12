//
//  SettingsView.swift
//  Focus
//
//  Created by Adam Ward on 11/11/2025.
//

import SwiftData
import SwiftUI

struct SettingsView: View {
    var onOpenStats: () -> Void = {}

    @State private var showImport = false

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
                    HStack {
                        NavigationLink(destination: ExportView()) {
                            Image(systemName: "square.and.arrow.up")
                            Text("Export CSV")
                        }
                    }
                    Button {
                        showImport = true
                    } label: {
                        HStack {
                            Image(systemName: "square.and.arrow.down")
                            Text("Import CSV")
                        }
                    }
                    .tint(.primary)
                })
            }.navigationTitle(Text("Settings"))
            .sheet(isPresented: $showImport) {
                ImportView(onOpenStats: onOpenStats)
            }
        }

    }
}
