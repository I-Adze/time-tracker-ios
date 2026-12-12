//
//  AllSessionsView.swift
//  Focus
//
//  Every session, newest first, grouped by day. Search notes, filter by tag,
//  tap to open a session or swipe to delete it.
//

import SwiftData
import SwiftUI

struct AllSessionsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Session.startDate, order: .reverse) private var sessions: [Session]
    @Query(sort: \Tag.name) private var tags: [Tag]

    @State private var tagFilter: PersistentIdentifier?
    @State private var search = ""
    @State private var editing: Session?
    @State private var now = Date()

    var body: some View {
        let shown = filterSessions(sessions, tag: tagFilter, search: search)
        let days = historyDays(shown, now: now)
        List {
            if !filterTags.isEmpty {
                Section { filterChips }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }

            ForEach(days) { day in
                Section {
                    ForEach(day.rows) { row in
                        HistoryListRow(row: row) { editing = row.session }
                    }
                } header: {
                    Text(dayHeaderLabel(day.day, total: day.total))
                }
            }
        }
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        .overlay {
            if days.isEmpty { emptyState }
        }
        .task {
            // Keeps a running session's time and its day total up to date.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                now = Date()
            }
        }
        .navigationTitle("All sessions")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search notes")
        .sheet(item: $editing) { SessionDetailSheet(session: $0) }
    }

    /// Tags that have at least one session, so every chip finds something.
    private var filterTags: [Tag] {
        let used = Set(sessions.compactMap { $0.tag?.persistentModelID })
        return tags.filter { used.contains($0.persistentModelID) }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(name: "All", isSelected: tagFilter == nil) { tagFilter = nil }
                ForEach(filterTags) { tag in
                    FilterChip(name: tag.name, isSelected: tagFilter == tag.persistentModelID) {
                        tagFilter = tag.persistentModelID
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !search.trimmingCharacters(in: .whitespaces).isEmpty {
            ContentUnavailableView.search(text: search)
        } else if let tagFilter, let tag = tags.first(where: { $0.persistentModelID == tagFilter }) {
            ContentUnavailableView("No \(tag.name) sessions", systemImage: "tag",
                                   description: Text("Sessions tagged \(tag.name) will appear here."))
        } else {
            ContentUnavailableView("No sessions yet", systemImage: "clock",
                                   description: Text("Sessions you time or add will appear here."))
        }
    }
}

// MARK: - Row

/// A tappable row with swipe to delete. The confirm is anchored here so it points at the row.
private struct HistoryListRow: View {
    let row: HistoryRow
    let onOpen: () -> Void

    @Environment(\.modelContext) private var context
    @State private var confirmingDelete = false

    var body: some View {
        Button(action: onOpen) { HistoryRowView(row: row) }
            .buttonStyle(.plain)
            .disabled(row.isLive)
            .accessibilityIdentifier("sessionRow")
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if !row.isLive {
                    // Not role: .destructive, which removes the row before the confirm.
                    Button { confirmingDelete = true } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .tint(.red)
                }
            }
            .confirmationDialog("Delete this session?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete session", role: .destructive) {
                    withAnimation { context.delete(row.session) }
                }
            } message: {
                Text("This \(DurationFormat.short(row.session.duration)) \(row.session.tag?.name ?? "untagged") session will be removed from your stats. This can’t be undone.")
            }
    }
}


struct HistoryRowView: View {
    let row: HistoryRow

    private var colour: Color {
        row.session.tag.map { colourFor($0.colour) } ?? Color(.systemGray3)
    }

    var body: some View {
        HStack(spacing: 12) {
            iconTile(colour: colour)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(row.session.tag?.name ?? "No Tag")
                        .font(.system(size: 16, weight: .semibold))
                    if row.isLive {
                        Text("LIVE")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.3)
                            .foregroundStyle(Color.green)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.green.opacity(0.14)))
                    }
                }
                Text(row.subtitle())
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(DurationFormat.short(row.seconds))
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
            if !row.isLive { chevron }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Filter chip

private struct FilterChip: View {
    let name: String
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Text(name)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(isSelected ? Color(.systemBackground) : Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(isSelected ? Color.primary : Color(.secondarySystemFill)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

#Preview {
    NavigationStack { AllSessionsView() }.modelContainer(previewContainer)
}
