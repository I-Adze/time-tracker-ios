//
//  TagListView.swift
//  Focus
//
//  Created by Adam Ward on 11/11/2025.
//

import SwiftUI
import SwiftData

enum Colour: String, CaseIterable, Identifiable {
    case red, blue, green
    var id: Self { self }
}

func colourFor(_ colourString: String) -> Color {
    switch colourString {
    case "red":
        return .red
    case "blue":
        return .blue
    case "green":
        return .green
    default:
        return .gray
    }
}

struct AddTagSheet: View {
    @State private var name: String = ""
    @State private var colour: Colour = Colour.red
    
    var onAdd: ((_ tag: Tag) -> Void)
    
    var body: some View {
        List {
            TextField("Name", text: $name)
            Picker("Colour", selection: $colour) {
                Text("Red").tag(Colour.red)
                Text("Blue").tag(Colour.blue)
                Text("Green").tag(Colour.green)
            }
            Button("Add") {
                let newTag = Tag(name: name, colour: colour.rawValue)
                onAdd(newTag)
            }
        }
    }
}

public struct TagListView: View {
    @Environment(\.modelContext) private var context
    @Query private var tags: [Tag]
    
    @State private var showAddTag: Bool = false
    
    public var body: some View {
        List {
            ForEach(tags) { tag in
                HStack {
                    Image(systemName: "circle.fill")
                        .foregroundColor(colourFor(tag.colour))
                    Text(tag.name)
                }
            }
            Button("Add Tag") {
                showAddTag = true
            }.sheet(isPresented: $showAddTag) {
                AddTagSheet { tag in
                    context.insert(tag)
                    showAddTag = false
                }
            }
        }
    }
}

#Preview {
    TagListView().modelContainer(for: [Tag.self])
}
