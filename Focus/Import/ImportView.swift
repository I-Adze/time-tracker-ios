//
//  ImportView.swift
//  Focus
//
//  Import CSV: pick where the file came from, line its tags up with yours,
//  review the sessions, then write them. Nothing is saved until the last step.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

private let successGreen = Color(red: 48 / 255, green: 177 / 255, blue: 79 / 255)

// MARK: - Flow state

enum ImportStep: Hashable {
    case tags, review, confirm
}

@MainActor
@Observable
final class ImportFlow {
    var format: ImportFormat = .forest
    var fileName = ""
    var sessions: [ImportedSession] = []
    var skippedRows = 0
    var choices: [String?: TagChoice] = [:]
    /// Sessions the user has taken out, including duplicates removed up front.
    var removed: Set<UUID> = []
    var duplicates: Set<UUID> = []
    var errorMessage: String?

    var isLoading = false

    /// Parses off the main actor (a large Forest file takes a second or two), then
    /// sets up tag choices and duplicates. Returns false and sets `errorMessage` on failure.
    func load(text: String, fileName: String, existingStarts: [Date], tags: [ImportTagOption]) async -> Bool {
        isLoading = true
        defer { isLoading = false }
        let format = format
        let result = await Task.detached(priority: .userInitiated) {
            Result { try format.parse(text) }
        }.value
        switch result {
        case .success(let parsed):
            self.fileName = fileName
            sessions = parsed.sessions
            skippedRows = parsed.skippedRows
            choices = defaultTagChoices(sourceTags: sourceTags.map(\.name), existing: tags)
            duplicates = duplicateIDs(
                sessions: sessions,
                existingStarts: existingStarts,
                precision: parsed.duplicatePrecision
            )
            removed = duplicates
            errorMessage = nil
            return true
        case .failure(let error):
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? "That file couldn't be read. Check it's a CSV and try again."
            return false
        }
    }

    var sourceTags: [SourceTagSummary] { sourceTagSummaries(sessions) }

    func choice(for source: String?) -> TagChoice { choices[source] ?? .noTag }

    /// Sessions whose tag isn't set to "Don't import", newest first.
    var reviewable: [ImportedSession] {
        sessions.filter { choice(for: $0.sourceTag) != .skip }.reversed()
    }

    /// What will actually be written, oldest first.
    var included: [ImportedSession] {
        sessions.filter { choice(for: $0.sourceTag) != .skip && !removed.contains($0.id) }
    }

    /// Distinct tags that will be created by importing `included`.
    var newTagNames: [String] {
        sourceTagSummaries(included).compactMap { summary in
            guard let name = summary.name, choice(for: name) == .create else { return nil }
            return name
        }
    }
}

// MARK: - Shared styling

private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(spacing: 0) { content() }
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
}

private func groupHeader(_ title: String) -> some View {
    Text(title)
        .font(.system(size: 13, weight: .semibold))
        .tracking(0.4)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
}

private func caption(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 13))
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
}

private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.accentColor))
    }
    .buttonStyle(.plain)
}

private func stepLabel(_ step: Int, _ detail: String? = nil) -> String {
    ["Step \(step) of 4", detail].compactMap { $0 }.joined(separator: " · ")
}

private func countWord(_ count: Int, _ noun: String) -> String {
    "\(count.formatted()) \(noun)\(count == 1 ? "" : "s")"
}

private let monthFormatter: DateFormatter = {
    let f = DateFormatter(); f.dateFormat = "MMMM yyyy"; return f
}()
private let dayFormatter: DateFormatter = {
    let f = DateFormatter(); f.dateFormat = "EEE d"; return f
}()
private let timeFormatter: DateFormatter = {
    let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
}()
private let rangeFormatter: DateFormatter = {
    let f = DateFormatter(); f.dateFormat = "d MMM yyyy"; return f
}()

// MARK: - Root (step 1: format)

struct ImportView: View {
    var onOpenStats: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Query private var existingSessions: [Session]
    @Query private var tags: [Tag]

    @State private var flow = ImportFlow()
    @State private var path: [ImportStep] = []
    @State private var showFilePicker = false
    @State private var isImporting = false

    private var tagOptions: [ImportTagOption] {
        tags.map { ImportTagOption(id: $0.uuid, name: $0.name, colour: $0.colour, isArchived: $0.archivedAt != nil) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            formatStep
                .navigationDestination(for: ImportStep.self) { step in
                    switch step {
                    case .tags:
                        ImportTagsStep(flow: flow, tags: tags, onNext: { path.append(.review) })
                    case .review:
                        ImportReviewStep(flow: flow, tags: tags, onNext: { path.append(.confirm) })
                    case .confirm:
                        ImportConfirmStep(
                            flow: flow,
                            tags: tags,
                            isImporting: $isImporting,
                            onOpenStats: {
                                onOpenStats()
                                dismiss()
                            },
                            onDone: { dismiss() }
                        )
                    }
                }
        }
        .interactiveDismissDisabled(isImporting || !path.isEmpty)
    }

    private var formatStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                caption(stepLabel(1))
                VStack(alignment: .leading, spacing: 6) {
                    groupHeader("WHERE IS THIS FILE FROM?")
                    card {
                        ForEach(Array(ImportFormat.allCases.enumerated()), id: \.element) { index, format in
                            if index > 0 { Divider() }
                            formatRow(format)
                        }
                    }
                    caption("You'll pick the file next. Nothing is saved until the last step.")
                }
                if let message = flow.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
        }
        .background(Color(.systemGroupedBackground))
        .disabled(flow.isLoading)
        .navigationTitle("Import CSV")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Cancel") { dismiss() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Group {
                if flow.isLoading {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Reading file…").font(.system(size: 15)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 17)
                } else {
                    primaryButton("Choose file") { showFilePicker = true }
                }
            }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.bar)
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.commaSeparatedText, .plainText]
        ) { result in
            handlePicked(result)
        }
    }

    private func formatRow(_ format: ImportFormat) -> some View {
        let selected = flow.format == format
        return Button {
            flow.format = format
            flow.errorMessage = nil
        } label: {
            HStack(spacing: 12) {
                Image(systemName: format.systemImage)
                    .font(.system(size: 18))
                    .foregroundStyle(format == .forest ? successGreen : Color.accentColor)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(format.title)
                        .font(.system(size: 16, weight: selected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                    Text(format.detail)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func handlePicked(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else {
            if case .failure = result {
                flow.errorMessage = "That file couldn't be opened. Try again."
            }
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            flow.errorMessage = "That file couldn't be opened. Try again."
            return
        }
        let text = String(decoding: data, as: UTF8.self)
        let fileName = url.lastPathComponent
        let existingStarts = existingSessions.map(\.startDate)
        let options = tagOptions
        Task {
            if await flow.load(text: text, fileName: fileName, existingStarts: existingStarts, tags: options) {
                path = [.tags]
            }
        }
    }
}

// MARK: - Step 2: match tags

private struct ImportTagsStep: View {
    @Bindable var flow: ImportFlow
    let tags: [Tag]
    let onNext: () -> Void

    private var sortedTags: [Tag] {
        tags.sorted { a, b in
            if (a.archivedAt == nil) != (b.archivedAt == nil) { return a.archivedAt == nil }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                caption(stepLabel(2, "\(countWord(flow.sessions.count, "session")), \(countWord(flow.sourceTags.count, "tag"))"))
                VStack(alignment: .leading, spacing: 6) {
                    groupHeader("FROM \(flow.format.title.uppercased()) → IN FOCUS")
                    card {
                        ForEach(Array(flow.sourceTags.enumerated()), id: \.element.id) { index, summary in
                            if index > 0 { Divider() }
                            row(summary)
                        }
                    }
                    let newCount = flow.newTagNames.count
                    caption(newCount == 0 ? "Every tag matches one you already have." : "\(countWord(newCount, "new tag")) will be created.")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Match tags")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Next", action: onNext)
            }
        }
    }

    private func row(_ summary: SourceTagSummary) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.name ?? "No tag")
                    .font(.system(size: 16))
                    .foregroundStyle(summary.name == nil ? .secondary : .primary)
                Text("\(summary.sessions.formatted()) · \(DurationFormat.short(summary.seconds))")
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            menu(for: summary.name)
        }
        .padding(.vertical, 11)
    }

    private func menu(for source: String?) -> some View {
        let current = flow.choice(for: source)
        return Menu {
            Picker("Tag", selection: Binding(
                get: { flow.choice(for: source) },
                set: { flow.choices[source] = $0 }
            )) {
                ForEach(sortedTags, id: \.uuid) { tag in
                    Text(tag.archivedAt == nil ? tag.name : "\(tag.name) (archived)")
                        .tag(TagChoice.existing(tag.uuid))
                }
                if let source {
                    Text("New tag “\(source)”").tag(TagChoice.create)
                }
                Text("No tag").tag(TagChoice.noTag)
                Text("Don't import").tag(TagChoice.skip)
            }
        } label: {
            HStack(spacing: 6) {
                if current == .create {
                    Text("New")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                }
                choiceLabel(current, source: source)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(source ?? "No tag") imports as \(choiceText(current, source: source))")
    }

    @ViewBuilder
    private func choiceLabel(_ choice: TagChoice, source: String?) -> some View {
        switch choice {
        case .existing(let id):
            if let tag = tags.first(where: { $0.uuid == id }) {
                HStack(spacing: 5) {
                    Circle().fill(colourFor(tag.colour)).frame(width: 8, height: 8)
                    Text(tag.name).foregroundStyle(.primary)
                }
                .font(.system(size: 15))
            }
        case .create:
            Text(source ?? "").font(.system(size: 15)).foregroundStyle(.primary)
        case .noTag:
            Text("No tag").font(.system(size: 15)).foregroundStyle(.secondary)
        case .skip:
            Text("Don't import").font(.system(size: 15)).foregroundStyle(.tertiary)
        }
    }

    private func choiceText(_ choice: TagChoice, source: String?) -> String {
        switch choice {
        case .existing(let id): return tags.first { $0.uuid == id }?.name ?? "a tag"
        case .create: return "new tag \(source ?? "")"
        case .noTag: return "no tag"
        case .skip: return "not imported"
        }
    }
}

// MARK: - Step 3: review

/// How a session's tag will look once imported, shared by review and confirm.
private struct ResolvedTagLook {
    let name: String?
    let colour: Color

    @MainActor
    static func lookup(flow: ImportFlow, tags: [Tag]) -> (String?) -> ResolvedTagLook {
        let newColours = newTagColours(for: flow.newTagNames, existingColours: tags.map(\.colour))
        let byID = Dictionary(tags.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        let choices = flow.choices
        return { source in
            switch choices[source] ?? .noTag {
            case .existing(let id):
                let tag = byID[id]
                return ResolvedTagLook(name: tag?.name, colour: colourFor(tag?.colour ?? ""))
            case .create:
                return ResolvedTagLook(name: source, colour: colourFor(newColours[source.map(tagMatchKey) ?? ""] ?? ""))
            case .noTag, .skip:
                return ResolvedTagLook(name: nil, colour: Color(.systemGray4))
            }
        }
    }
}

private struct ImportReviewStep: View {
    @Bindable var flow: ImportFlow
    let tags: [Tag]
    let onNext: () -> Void

    private struct Month: Identifiable {
        let id: Date
        var sessions: [ImportedSession]
    }

    private var months: [Month] {
        let calendar = Calendar.current
        var result: [Month] = []
        for session in flow.reviewable {
            let month = calendar.dateInterval(of: .month, for: session.start)?.start ?? session.start
            if result.last?.id == month {
                result[result.count - 1].sessions.append(session)
            } else {
                result.append(Month(id: month, sessions: [session]))
            }
        }
        return result
    }

    var body: some View {
        let included = flow.included
        let look = ResolvedTagLook.lookup(flow: flow, tags: tags)
        let total = included.reduce(0) { $0 + $1.duration }
        List {
            Section {
                EmptyView()
            } header: {
                Text(stepLabel(3, "\(included.count.formatted()) of \(flow.reviewable.count.formatted()) · \(DurationFormat.short(total))"))
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .textCase(nil)
            } footer: {
                Text("Swipe a session to leave it out. Sessions you already track start out removed.")
                    .font(.system(size: 13))
            }
            ForEach(months) { month in
                Section {
                    ForEach(month.sessions) { session in
                        row(session, look: look(session.sourceTag))
                    }
                } header: {
                    let removed = month.sessions.filter { flow.removed.contains($0.id) }.count
                    Text([monthFormatter.string(from: month.id), removed > 0 ? "\(removed) removed" : nil]
                        .compactMap { $0 }
                        .joined(separator: " · "))
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button("Restore all") { flow.removed = [] }
                    .disabled(flow.removed.isEmpty)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Next", action: onNext).disabled(included.isEmpty)
            }
        }
    }

    private func row(_ session: ImportedSession, look: ResolvedTagLook) -> some View {
        let isRemoved = flow.removed.contains(session.id)
        let crossesMidnight = !Calendar.current.isDate(session.start, inSameDayAs: session.end.addingTimeInterval(-1))
        return HStack(spacing: 10) {
            Circle()
                .fill(isRemoved ? Color(.systemGray4) : look.colour)
                .frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 2) {
                Text(look.name ?? "No tag")
                    .font(.system(size: 16))
                    .foregroundStyle(isRemoved || look.name == nil ? .secondary : .primary)
                    .strikethrough(isRemoved)
                HStack(spacing: 4) {
                    Text("\(dayFormatter.string(from: session.start)) · \(timeFormatter.string(from: session.start))–\(timeFormatter.string(from: session.end))")
                    if crossesMidnight {
                        Image(systemName: "moon.fill").accessibilityLabel("ends the next day")
                    }
                    if flow.duplicates.contains(session.id) {
                        Text("· Already tracked")
                    }
                }
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
            Spacer()
            if isRemoved {
                Button("Restore") { flow.removed.remove(session.id) }
                    .font(.system(size: 14, weight: .medium))
                    .buttonStyle(.borderless)
            } else {
                Text(DurationFormat.short(session.duration))
                    .font(.system(size: 15))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .swipeActions(edge: .trailing) {
            if isRemoved {
                Button("Restore") { flow.removed.remove(session.id) }.tint(.accentColor)
            } else {
                Button("Remove") { flow.removed.insert(session.id) }.tint(.red)
            }
        }
    }
}

// MARK: - Step 4: import

private struct ImportConfirmStep: View {
    @Bindable var flow: ImportFlow
    let tags: [Tag]
    @Binding var isImporting: Bool
    let onOpenStats: () -> Void
    let onDone: () -> Void

    @Environment(\.modelContext) private var context

    @State private var progress = (done: 0, total: 0)
    @State private var outcome: ImportOutcome?
    @State private var failed = false

    var body: some View {
        Group {
            if let outcome {
                doneContent(outcome)
            } else {
                confirmContent
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Import")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isImporting || outcome != nil)
    }

    private var confirmContent: some View {
        let included = flow.included
        let skipped = flow.sessions.count - included.count + flow.skippedRows
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                caption(stepLabel(4, flow.fileName))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    tile("Sessions", included.count.formatted())
                    tile("Time", formatHours(included.reduce(0) { $0 + $1.duration }))
                    tile("New tags", flow.newTagNames.count.formatted())
                    tile("Skipped", skipped.formatted())
                }
                if let first = included.first, let last = included.last {
                    caption("\(rangeFormatter.string(from: first.start)) – \(rangeFormatter.string(from: last.start))")
                }
                if flow.skippedRows > 0 {
                    caption("\(countWord(flow.skippedRows, "row")) in the file couldn't be read and won't be imported.")
                }
                if isImporting {
                    VStack(alignment: .leading, spacing: 8) {
                        ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                        Text("Importing… \(progress.done.formatted()) of \(progress.total.formatted())")
                            .font(.system(size: 13))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
                } else {
                    primaryButton("Import \(countWord(included.count, "session"))") { runImport() }
                        .disabled(included.isEmpty)
                }
                if failed {
                    Label("The sessions couldn't be saved. Nothing was imported. Try again.", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.red)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
        }
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 13)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 22, weight: .semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemGroupedBackground)))
    }

    private func doneContent(_ outcome: ImportOutcome) -> some View {
        VStack(spacing: 14) {
            Spacer()
            ZStack {
                Circle().fill(successGreen.opacity(0.12)).frame(width: 62, height: 62)
                Image(systemName: "checkmark")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(successGreen)
            }
            Text("Import complete").font(.system(size: 22, weight: .bold))
            Text(doneSubtitle(outcome))
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)
            Spacer()
            primaryButton("View stats", action: onOpenStats)
            Button("Done", action: onDone)
                .font(.system(size: 17, weight: .medium))
                .padding(.bottom, 12)
        }
        .padding(.horizontal, 20)
    }

    private func doneSubtitle(_ outcome: ImportOutcome) -> String {
        let base = "\(countWord(outcome.sessions, "session")) added from \(flow.format == .forest ? "Forest" : flow.fileName)"
        return outcome.tags > 0 ? "\(base), with \(countWord(outcome.tags, "new tag"))." : "\(base)."
    }

    private func runImport() {
        let sessions = flow.included
        let choices = flow.choices
        failed = false
        isImporting = true
        progress = (0, sessions.count)
        Task { @MainActor in
            defer { isImporting = false }
            do {
                outcome = try await applyImport(sessions: sessions, choices: choices, container: context.container) { done, total in
                    progress = (done, total)
                }
            } catch {
                // applyImport's private context is discarded; the app's own context is untouched.
                failed = true
            }
        }
    }
}
