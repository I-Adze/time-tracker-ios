//
//  ContentView.swift
//  Focus
//
//  Created by Adam Ward on 09/11/2025.
//

import SwiftData
import SwiftUI

struct TimerView: View {
    var body: some View {
        
    }
}

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query private var allTimers: [TimerState]
    @Query private var allSessions: [Session]
    
    @State private var timerState: TimerState?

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
            Image(systemName: "tree")
                .imageScale(.large)
                .foregroundStyle(.tint)

            Text("\(elapsedTimeString)").onReceive(timer) { _ in
                if let timerState {
                    DispatchQueue.main.async {
                        timerState.session.duration = Date().timeIntervalSince(timerState.session.startDate)
                    }
                }
            }
            
            if timerState != nil {
                Button("Stop") {
                    timerState!.session.duration = elapsedTime
                    context.insert(timerState!.session)
                    context.delete(timerState!)
                    timerState = nil
                }
            } else {
                Button("Start") {
                    timerState = TimerState(session: Session(startDate: Date()))
                    context.insert(timerState!)
                }
            }
            
            ForEach(allSessions, id: \.id) { session in
                Text("\(session.startDate) - \(session.duration)")
            }
            Text("Gap")
            ForEach(allTimers, id: \.id) { timerState in
                Text("\(timerState.session.startDate) - \(timerState.session.duration)")
            }
        }
        .padding().onAppear {
            timerState = allTimers.first
        }
    }
}

#Preview {
    ContentView().modelContainer(for: [Session.self, TimerState.self])
}
