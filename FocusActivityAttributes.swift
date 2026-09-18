//
//  File.swift
//  Focus
//
//  Created by Adam Ward on 10/09/2026.
//

import ActivityKit
import Foundation

struct FocusActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        // The session start; the widget renders a self-counting timer from this.
        var startDate: Date
    }

    // Fixed for the life of the activity.
    var tagName: String
    var tagColour: String
}
