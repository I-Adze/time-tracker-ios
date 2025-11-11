//
//  TimerOptions.swift
//  Focus
//
//  Created by Adam Ward on 11/11/2025.
//

import SwiftUI
import SwiftData

public struct TimerOptionsView: View {
    @Query var tags: [Tag]
    
    @State var selectedTag: Tag?
    
    var onSelect: (_: Tag) -> Void
    
    public var body: some View {
        Form {
            Picker("Tag", selection: $selectedTag) {
                ForEach(tags) { tag in
                    Text(tag.name).tag(tag)
                }
            }.onChange(of: selectedTag) { _, newValue in
                if let newValue {
                    onSelect(newValue)
                }
            }
        }
    }
}

#Preview {
    TimerOptionsView(onSelect:  { t in print(t)}    ).modelContainer(for: [Settings.self, Tag.self])
}
