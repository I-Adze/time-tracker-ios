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
    
    @State private var selectedTag: Tag?
    
    public var body: some View {
        Form {
            Picker("Tag", selection: $selectedTag) {
                ForEach(tags) { tag in
                    Text(tag.name).tag(tag)
                }
            }
        }
    }
}

#Preview {
    TimerOptionsView().modelContainer(for: [Tag.self])
}
