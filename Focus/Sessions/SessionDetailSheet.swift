//
//  SessionDetailSheet.swift
//  Focus
//
//  Review, correct or delete a finished session.
//

import SwiftData
import SwiftUI

struct SessionDetailSheet: View {
    let session: Session

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var tags: [Tag]
    @Query private var sessions: [Session]

    @State private var draft: SessionDraft
    @State private var confirmingDelete = false
    @State private var deleteOnClose = false

    init(session: Session) {
        self.session = session
        _draft = State(initialValue: SessionDraft(session: session))
    }

    var body: some View {
        NavigationStack {
            SessionForm(
                draft: $draft,
                tags: pickableTags(tags, keeping: draft.tag),
                overlap: draft.overlapping(in: sessions, excluding: session),
                header: { hero },
                footer: {
                    Section {
                        Button("Delete session", role: .destructive) { confirmingDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                }
            )
            .navigationTitle("Session")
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
            .confirmationDialog("Delete this session?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete session", role: .destructive) {
                    // Calling dismiss() here would only close the dialog. Close the sheet
                    // once the dialog has gone, and delete after that so nothing renders a
                    // deleted model.
                    deleteOnClose = true
                }
            } message: {
                Text("This \(DurationFormat.short(session.duration)) \(session.tag?.name ?? "untagged") session will be removed from your stats. This can’t be undone.")
            }
        }
        .onChange(of: confirmingDelete) { _, showing in
            if !showing && deleteOnClose { dismiss() }
        }
        .onDisappear {
            if deleteOnClose { context.delete(session) }
        }
    }

    private var hero: some View {
        Section {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(draft.tag.map { colourFor($0.colour) } ?? Color(.systemGray3))
                        .frame(width: 9, height: 9)
                    Text(draft.tag?.name ?? "No Tag")
                        .font(.system(size: 17, weight: .semibold))
                }
                Text(draft.endsBeforeStart ? "—" : DurationFormat.short(draft.duration))
                    .font(.system(size: 44, weight: .bold))
                    .monospacedDigit()
                Text(rangeText)
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .listRowBackground(Color.clear)
        }
    }

    private var rangeText: String {
        let calendar = Calendar.current
        let day = DateFormatter(); day.dateFormat = "EEE d MMM"
        let time = DateFormatter(); time.dateFormat = "HH:mm"
        let dayLabel = calendar.isDateInToday(draft.start) ? "Today"
            : calendar.isDateInYesterday(draft.start) ? "Yesterday"
            : day.string(from: draft.start)
        let sameDay = calendar.isDate(draft.start, inSameDayAs: draft.end)
        let endLabel = sameDay ? time.string(from: draft.end) : "\(day.string(from: draft.end)) \(time.string(from: draft.end))"
        return "\(dayLabel) · \(time.string(from: draft.start)) – \(endLabel)"
    }

    private func save() {
        draft.apply(to: session)
        dismiss()
    }
}
