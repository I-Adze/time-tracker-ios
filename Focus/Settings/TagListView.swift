//
//  TagListView.swift
//  Focus
//
//  Created by Adam Ward on 11/11/2025.
//

import SwiftData
import SwiftUI

struct AddTagSheet: View {
    @State private var name: String = ""
    @State private var selectedColour: String = tagColours.first?.name ?? "gray"

    var onAdd: ((_ tag: Tag) -> Void)

    private let columns = [GridItem(.adaptive(minimum: 44), spacing: 12)]

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)
            }
            Section("Colour") {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(tagColours) { tagColour in
                        Circle()
                            .fill(tagColour.color)
                            .frame(width: 36, height: 36)
                            .overlay {
                                if tagColour.name == selectedColour {
                                    Image(systemName: "checkmark")
                                        .font(.headline.bold())
                                        .foregroundStyle(.white)
                                }
                            }
                            .overlay {
                                Circle().stroke(Color.primary,
                                    lineWidth: tagColour.name == selectedColour ? 2 : 0)
                            }
                            .onTapGesture { selectedColour = tagColour.name }
                            .accessibilityLabel(tagColour.name)
                            .accessibilityAddTraits(
                                tagColour.name == selectedColour ? [.isSelected] : []
                            )
                    }
                }
                .padding(.vertical, 4)
            }
            Button("Add") {
                onAdd(Tag(name: name.trimmingCharacters(in: .whitespacesAndNewlines), colour: selectedColour))
            }
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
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
    TagListView().modelContainer(previewContainer)
}
