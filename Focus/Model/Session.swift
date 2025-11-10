//
//  Session.swift
//  Focus
//
//  Created by Adam Ward on 10/11/2025.
//

import SwiftData
import SwiftUI

@Model
class Session {
    var startDate: Date
    var duration: TimeInterval
    
    init(startDate: Date, duration: TimeInterval = 0) {
        self.startDate = startDate
        self.duration = duration
    }
}

@Model
class TimerState {
    var session: Session
    init(session: Session) {
        self.session = session
    }
}
