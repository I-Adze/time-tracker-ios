//
//  AddSessionSheet.swift
//  Focus
//
//  Manually add a session that already happened.
//

import SwiftData
import SwiftUI

struct AddSessionSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var tags: [Tag]
    @Query private var sessions: [Session]
    @AppStorage("selectedTagID") private var selectedTagID: UUID?

    @State private var draft: SessionDraft

    /// - Parameter day: a past day to add to (pre-fills 09:00–10:00), or nil for the hour ending now.
    init(day: Date? = nil) {
        _draft = State(initialValue: day.map { SessionDraft.morning(of: $0, tag: nil) } ?? SessionDraft.lastHour(tag: nil))
    }

    var body: some View {
        NavigationStack {
            SessionForm(
                draft: $draft,
                tags: pickableTags(tags, keeping: draft.tag),
                overlap: draft.overlapping(in: sessions),
                header: { EmptyView() },
                footer: { EmptyView() }
            )
            .navigationTitle("Add session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) { Image(systemName: "checkmark") }
                        .accessibilityLabel("Save")
                        .disabled(!draft.isValid())
                }
            }
        }
        .onAppear {
            if draft.tag == nil {
                draft.tag = tags.first { $0.uuid == selectedTagID && $0.archivedAt == nil }
                    ?? tags.first { $0.archivedAt == nil }
            }
        }
    }

    private func save() {
        let session = Session(startDate: draft.start, tag: draft.tag)
        draft.apply(to: session)
        context.insert(session)
        dismiss()
    }
}

#Preview {
    AddSessionSheet().modelContainer(previewContainer)
}
