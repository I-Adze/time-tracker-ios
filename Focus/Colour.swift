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
    // Custom shades. Appended so the colours handed out first (e.g. on import) stay the same.
    TagColour(name: "lime", color: rgb(140, 204, 38)),
    TagColour(name: "forest", color: rgb(34, 139, 76)),
    TagColour(name: "olive", color: rgb(128, 128, 38)),
    TagColour(name: "gold", color: rgb(217, 166, 33)),
    TagColour(name: "coral", color: rgb(255, 127, 102)),
    TagColour(name: "rose", color: rgb(230, 77, 115)),
    TagColour(name: "maroon", color: rgb(140, 26, 51)),
    TagColour(name: "plum", color: rgb(140, 64, 140)),
    TagColour(name: "lavender", color: rgb(166, 140, 242)),
    TagColour(name: "navy", color: rgb(26, 51, 140)),
    TagColour(name: "sky", color: rgb(102, 179, 255)),
    TagColour(name: "slate", color: rgb(102, 120, 140)),
]

private func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
    Color(red: red / 255, green: green / 255, blue: blue / 255)
}

func colourFor(_ colourString: String) -> Color {
    tagColours.first(where: { $0.name == colourString })?.color ?? .gray
}
