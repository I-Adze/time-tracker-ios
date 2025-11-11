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
    var name: String
    var colour: String
    var selected: Bool = false
    
    init(name: String, colour: String, selected: Bool = false) {
        self.name = name
        self.colour = colour
        self.selected = selected
    }
}
