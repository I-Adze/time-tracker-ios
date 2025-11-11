//
//  StatsView.swift
//  Focus
//
//  Created by Adam Ward on 11/11/2025.
//

import SwiftUI
import SwiftData

public struct StatsView: View {
    @Query private var sessions: [Session]
    
    public var body: some View {
        ForEach(sessions) {
            session in Text("\(session.startDate)")
            Text("\(session.tag?.name ?? "nil")")
            Text("\(session.duration)")
        }
    }
}
