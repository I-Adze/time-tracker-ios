//
//  ContentView.swift
//  Focus
//
//  Created by Adam Ward on 09/11/2025.
//

import SwiftData
import SwiftUI

struct TimerView: View {
    @Environment(\.modelContext) private var context
    @Query private var allTimers: [TimerState]
    @Query private var allSessions: [Session]
    @Query private var tags: [Tag]

    @State private var optionsSheetOpen = false

    private var timerState: TimerState? {
        allTimers.first
    }

    private let timer = Timer.publish(every: 1, on: .main, in: .common)
        .autoconnect()

    private var elapsedTime: TimeInterval {
        timerState?.session.duration ?? 0
    }
    private var elapsedTimeString: String {
        let minutes = Int(elapsedTime) / 60
        let seconds = Int(elapsedTime) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var body: some View {
        VStack {
            Button(
                action: {
                    optionsSheetOpen = true
                },
                label: {
                    Image(systemName: "tree.circle")
                        .imageScale(.large)
                        .font(.largeTitle)
                        .foregroundStyle(.tint)
                }
            ).sheet(isPresented: $optionsSheetOpen) {
                TimerOptionsView(
                    selectedTag: tags.first(where: { $0.selected == true }),
                    onSelect: { t in t.selected = true }
                )
            }
            Text(
                "\(tags.first(where: {t in t.selected == true})?.name ?? "Select a tag")"
            )
            Text("\(elapsedTimeString)").onReceive(timer) { _ in
                if let timerState {
                    timerState.session.duration = Date().timeIntervalSince(
                        timerState.session.startDate
                    )
                }
            }.padding()

            if timerState != nil {
                Button("Stop") {
                    context.insert(timerState!.session)
                    context.delete(timerState!)
                }
            } else {
                Button("Start") {
                    context.insert(
                        TimerState(
                            session: Session(
                                startDate: Date(),
                                tag: tags.first(where: { $0.selected == true })
                            )
                        )
                    )
                }
            }
        }
        .padding()
    }
}

#Preview {
    TimerView().modelContainer(for: [
        Session.self, TimerState.self, Settings.self,
    ])
}
