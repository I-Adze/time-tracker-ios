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
    var startDate: Date = Date()
    var duration: TimeInterval = 0
    var tag: Tag?
    var notes: String?
    /// The Forest tree planted for this session, kept from imports in case it's useful later.
    var treeType: String?
    // Inverse of TimerState.session so CloudKit can mirror the relationship.
    var timerState: TimerState?

    init(startDate: Date, tag: Tag?, duration: TimeInterval = 0) {
        self.startDate = startDate
        self.duration = duration
        self.tag = tag
    }
}

@Model
class TimerState {
    // Optional + inverse: CloudKit requires relationships to be optional and paired.
    @Relationship(inverse: \Session.timerState)
    var session: Session?

    init(session: Session?) {
        self.session = session
    }
}
