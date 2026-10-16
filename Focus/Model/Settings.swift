//
//  Settings.swift
//  Focus
//
//  Created by Adam Ward on 11/11/2025.
//

import SwiftUI
import SwiftData

@Model
class Settings {
    
    init() {
    }
}

@Model
class Tag {
    var uuid: UUID = UUID()
    var name: String = ""
    var colour: String = ""
    var archivedAt: Date?
    // Inverse of Session.tag. Nullify so deleting a tag detaches its history
    // rather than deleting past sessions.
    @Relationship(deleteRule: .nullify, inverse: \Session.tag)
    var sessions: [Session]? = []

    init(name: String, colour: String) {
        self.name = name
        self.colour = colour
    }
}
