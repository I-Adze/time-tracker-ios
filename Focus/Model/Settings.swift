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
    var tags: [Tag]
    
    init(tags: [Tag] = []) {
        self.tags = tags
    }
}

@Model
class Tag {
    var name: String
    var colour: String
    
    init(name: String, colour: String) {
        self.name = name
        self.colour = colour
    }
}
