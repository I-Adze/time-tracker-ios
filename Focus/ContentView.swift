//
//  ContentView.swift
//  Focus
//
//  Created by Adam Ward on 09/11/2025.
//

import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query private var sessions: [Session]
    @State private var currentSessionId: PersistentIdentifier?

    private let timer = Timer.publish(every: 1, on: .main, in: .common)
        .autoconnect()

    @State private var elapsedTime: TimeInterval = 0
    private var elapsedTimeString: String {
        let minutes = Int(elapsedTime) / 60
        let seconds = Int(elapsedTime) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var body: some View {
        VStack {
            Image(systemName: "globe")
                .imageScale(.large)
                .foregroundStyle(.tint)

            Text("\(elapsedTimeString)").onReceive(timer) { _ in
                if let session = sessions.first(where: {
                    $0.persistentModelID == currentSessionId
                }) {
                    elapsedTime = Date().timeIntervalSince(session.startDate)
                }
            }

            if currentSessionId == nil {
                Button("Start") {
                    let session = Session(startDate: Date())
                    context.insert(session)
                    currentSessionId = session.persistentModelID
                }
            } else {
                Button("Stop") {
                    if let sessionID = currentSessionId,
                        let session = sessions.first(where: {
                            $0.persistentModelID == sessionID
                        })
                    {
                        // Modify the session
                        session.duration = elapsedTime
                    }
                    currentSessionId = nil
                    elapsedTime = 0
                }
            }
        }
        .padding()
    }
}

#Preview {
    ContentView().modelContainer(for: Session.self)
}
