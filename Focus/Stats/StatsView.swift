//
//  StatsView.swift
//  Focus
//
//  Created by Adam Ward on 11/11/2025.
//

import SwiftData
import SwiftUI
import Charts

public struct SessionView: View {
    var session: Session

    public var body: some View {
        HStack {
            if let tag = session.tag {
                Image(systemName: "circle.fill")
                    .foregroundColor(colourFor(tag.colour))
                Text("\(tag.name)")
            }
            Text("\(session.startDate.formatted(date: .abbreviated, time: .omitted))")
            DurationView(elapsedTime: session.duration)
        }
    }
}

public struct StatsView: View {
    @Query private var sessions: [Session]

    public var body: some View {
        Text("History").font(.title).padding()
        
        ForEach(sessions.sorted(by: { (a, b) in a.startDate > b.startDate })) {
            session in SessionView(session: session)
        }
        
        Text("Stats").font(.title).padding()
        
        TagChartView(sessionsByTag: Dictionary(grouping: sessions, by: \.tag))
    }
}

#Preview {
    StatsView().modelContainer(for: [Session.self])
}
