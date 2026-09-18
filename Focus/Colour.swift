//
//  Colour.swift
//  Focus
//
//  Created by Adam Ward on 10/09/2026.
//

import SwiftUI

struct TagColour: Identifiable, Hashable {
    let name: String
    let color: Color
    var id: String { name }
}

// Single source of truth for tag colours. Add an entry here and it shows up
// in the picker, tag list, stats, and Live Activity automatically.
let tagColours: [TagColour] = [
    TagColour(name: "red", color: .red),
    TagColour(name: "orange", color: .orange),
    TagColour(name: "yellow", color: .yellow),
    TagColour(name: "green", color: .green),
    TagColour(name: "mint", color: .mint),
    TagColour(name: "teal", color: .teal),
    TagColour(name: "cyan", color: .cyan),
    TagColour(name: "blue", color: .blue),
    TagColour(name: "indigo", color: .indigo),
    TagColour(name: "purple", color: .purple),
    TagColour(name: "pink", color: .pink),
    TagColour(name: "brown", color: .brown),
    TagColour(name: "gray", color: .gray),
]

func colourFor(_ colourString: String) -> Color {
    tagColours.first(where: { $0.name == colourString })?.color ?? .gray
}
