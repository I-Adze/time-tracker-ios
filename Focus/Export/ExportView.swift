//
//  ExportView.swift
//  Focus
//
//  Export CSV: configure the shape of the file, then share or save it.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

private let successGreen = Color(red: 48 / 255, green: 177 / 255, blue: 79 / 255)

struct CSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct ExportView: View {
    @Query(sort: \Session.startDate) private var sessions: [Session]
    @Environment(\.dismiss) private var dismiss

    var showsCloseButton = false

    // Persisted: people export the same shape repeatedly.
    @Query private var tags: [Tag]

    @AppStorage("exportRangeKind") private var rangeKind: ExportRangeKind = .thisYear
    @AppStorage("exportGranularity") private var granularity: ExportGranularity = .session
    @AppStorage("exportIncludeNotes") private var includeNotes = true
    @AppStorage("exportIncludeSeconds") private var includeSeconds = false
    @AppStorage("exportDateFormat") private var dateFormat: ExportDateFormat = .iso
    @AppStorage("exportCustomStart") private var customStartStamp: Double = 0
    @AppStorage("exportCustomEnd") private var customEndStamp: Double = 0
    @AppStorage("exportCategoryIDs") private var categoryIDsRaw = ""

    @State private var showCategories = false
    @State private var showCustomRange = false

    private enum Phase { case configure, building, ready, empty, error }

    private struct ExportedFile {
        let url: URL
        let name: String
        let bytes: Int
        let data: Data
    }

    @State private var phase: Phase = .configure
    @State private var showSheet = false
    @State private var showFileExporter = false
    @State private var progress = (done: 0, total: 0)
    @State private var file: ExportedFile?
    @State private var buildTask: Task<Void, Never>?

    // MARK: Derived

    private var config: ExportConfig {
        ExportConfig(
            rangeKind: rangeKind,
            customStart: customStart,
            customEnd: customEnd,
            granularity: granularity,
            selectedCategoryIDs: selectedCategoryIDs,
            includeNotes: includeNotes,
            includeSeconds: includeSeconds,
            dateFormat: dateFormat
        )
    }

    private var categories: [ExportCategory] {
        tags.map {
            ExportCategory(id: $0.uuid, name: $0.name, colour: $0.colour, archivedAt: $0.archivedAt)
        }
    }

    /// Archived categories are excluded until explicitly ticked.
    private var defaultCategoryIDs: Set<UUID> {
        Set(categories.filter { $0.archivedAt == nil }.map(\.id))
    }

    private var selectedCategoryIDs: Set<UUID> {
        let stored = Set(categoryIDsRaw.split(separator: ",").compactMap { UUID(uuidString: String($0)) })
        return stored.isEmpty ? defaultCategoryIDs : stored
    }

    private var categorySelection: Binding<Set<UUID>> {
        Binding(
            get: { selectedCategoryIDs },
            set: { categoryIDsRaw = $0.map(\.uuidString).joined(separator: ",") }
        )
    }

    private var customStart: Date {
        customStartStamp > 0
            ? Date(timeIntervalSince1970: customStartStamp)
            : Calendar.current.date(byAdding: .day, value: -29, to: Calendar.current.startOfDay(for: Date()))
                ?? Date()
    }

    private var customEnd: Date {
        customEndStamp > 0
            ? Date(timeIntervalSince1970: customEndStamp)
            : Calendar.current.startOfDay(for: Date())
    }

    private var earliest: Date? { sessions.map(\.startDate).min() }
    private var range: DateRange { exportRange(config: config, earliest: earliest) }

    /// Every session in range, whatever its category — the basis for the picker counts.
    private var rowsInRange: [ExportRow] {
        sessions
            .filter { range.contains($0.startDate) }
            .map {
                ExportRow(
                    start: $0.startDate,
                    duration: $0.duration,
                    categoryID: $0.tag?.uuid,
                    category: $0.tag?.name ?? "No category",
                    note: $0.notes ?? ""
                )
            }
    }

    /// What will actually be written, once category selection is applied.
    private var rows: [ExportRow] {
        rowsInRange.filter { row in
            guard let id = row.categoryID else { return true }
            return selectedCategoryIDs.contains(id)
        }
    }

    private var sessionCount: Int { rows.count }
    private var dayCategoryCount: Int { dayCategoryRowCount(rows) }
    private var rowCount: Int { exportRowCount(rows, granularity: granularity) }

    private func sessionsWord(_ count: Int) -> String {
        "\(count) session\(count == 1 ? "" : "s")"
    }

    // MARK: Body

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                rangeGroup
                granularityGroup
                columnsGroup
                previewGroup
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Export CSV")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { footer }
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showSheet, onDismiss: { phase = .configure }) {
            resultSheet
        }
        .fileExporter(
            isPresented: $showFileExporter,
            document: file.map { CSVDocument(data: $0.data) },
            contentType: .commaSeparatedText,
            defaultFilename: file?.name.replacingOccurrences(of: ".csv", with: "")
        ) { _ in }
        .sheet(isPresented: $showCategories) {
            CategoriesPickerSheet(
                stats: exportCategoryStats(rows: rowsInRange, categories: categories),
                selection: categorySelection
            )
        }
        .sheet(isPresented: $showCustomRange) {
            CustomRangePickerSheet(
                start: Binding(
                    get: { customStart },
                    set: { customStartStamp = $0.timeIntervalSince1970 }
                ),
                end: Binding(
                    get: { customEnd },
                    set: { customEndStamp = $0.timeIntervalSince1970 }
                ),
                summary: exportRangeSummary(rows: rows, categories: categories, range: range),
                rangeLabel: exportRangeLabel(range)
            )
        }
    }

    // MARK: Groups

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

    private func selectRow(
        title: String,
        subtitle: String? = nil,
        trailing: String? = nil,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: selected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let trailing {
                    Text(trailing)
                        .font(.system(size: 15))
                        .foregroundStyle(.tertiary)
                }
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
    }

    private func toggleRow(_ title: String, subtitle: String? = nil, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 16))
                if let subtitle {
                    Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(successGreen)
        }
        .padding(.vertical, 11)
    }

    private func pushRow(
        title: String,
        value: String? = nil,
        selected: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 16, weight: selected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                Spacer()
                if let value {
                    Text(value).font(.system(size: 15)).foregroundStyle(.secondary)
                }
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(.tertiaryLabel))
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var categoriesValue: String {
        selectedCategoryIDs.count == categories.count
            ? "All \(categories.count)"
            : "\(selectedCategoryIDs.count) of \(categories.count)"
    }

    private var rangeGroup: some View {
        VStack(alignment: .leading, spacing: 6) {
            groupHeader("RANGE")
            card {
                selectRow(
                    title: ExportRangeKind.everything.title,
                    trailing: exportSinceLabel(earliest: earliest),
                    selected: rangeKind == .everything
                ) { rangeKind = .everything }
                Divider()
                selectRow(
                    title: ExportRangeKind.thisYear.title,
                    selected: rangeKind == .thisYear
                ) { rangeKind = .thisYear }
                Divider()
                pushRow(
                    title: ExportRangeKind.custom.title,
                    selected: rangeKind == .custom
                ) {
                    rangeKind = .custom
                    showCustomRange = true
                }
            }
            caption("\(exportRangeLabel(range)) · \(sessionsWord(sessionCount))")
        }
    }

    private var granularityGroup: some View {
        VStack(alignment: .leading, spacing: 6) {
            groupHeader("ONE ROW PER")
            card {
                selectRow(
                    title: ExportGranularity.session.title,
                    subtitle: "\(ExportGranularity.session.detail) — \(sessionCount) rows",
                    selected: granularity == .session
                ) { granularity = .session }
                Divider()
                selectRow(
                    title: ExportGranularity.dayCategory.title,
                    subtitle: "\(ExportGranularity.dayCategory.detail) — \(dayCategoryCount) rows",
                    selected: granularity == .dayCategory
                ) { granularity = .dayCategory }
            }
        }
    }

    private var columnsGroup: some View {
        VStack(alignment: .leading, spacing: 6) {
            groupHeader("COLUMNS")
            card {
                pushRow(title: "Categories", value: categoriesValue) { showCategories = true }
                Divider()
                toggleRow("Include notes", isOn: $includeNotes)
                Divider()
                toggleRow(
                    "Duration in seconds",
                    subtitle: "Adds a numeric column beside 2h 11m",
                    isOn: $includeSeconds
                )
                Divider()
                Menu {
                    ForEach(ExportDateFormat.allCases) { option in
                        Button(option.title) { dateFormat = option }
                    }
                } label: {
                    HStack {
                        Text("Date format").font(.system(size: 16)).foregroundStyle(.primary)
                        Spacer()
                        Text(dateFormat.title).font(.system(size: 15)).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(.tertiaryLabel))
                    }
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
            }
        }
    }

    private var previewGroup: some View {
        VStack(alignment: .leading, spacing: 6) {
            groupHeader("PREVIEW · FIRST 2 ROWS")
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 7) {
                    let lines = csvPreviewLines(rows: rows, config: config)
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        Text(line)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(index == 0 ? Color.white.opacity(0.55) : Color.white)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .padding(.vertical, 14)
                .padding(.horizontal, 16)
            }
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(red: 28 / 255, green: 31 / 255, blue: 38 / 255))
            )
            .accessibilityHidden(true)
            caption("Scroll the preview to see every column you’ve turned on.")
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button(action: startExport) {
                Text(sessionCount == 0 ? "Nothing to export" : "Export \(sessionsWord(sessionCount))")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 17)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(sessionCount == 0 ? Color(.systemGray3) : Color.accentColor)
                    )
            }
            .buttonStyle(.plain)
            .disabled(sessionCount == 0)
            .accessibilityLabel(
                sessionCount == 0
                    ? "Nothing to export"
                    : "Export \(sessionsWord(sessionCount)), \(rowCount) rows"
            )
            caption("Roughly \(formatBytes(estimatedExportBytes(rowCount: rowCount, config: config))) · builds on this device")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(.bar)
    }

    // MARK: Result sheet

    @ViewBuilder
    private var resultSheet: some View {
        VStack(spacing: 16) {
            Capsule()
                .fill(Color(.tertiaryLabel))
                .frame(width: 38, height: 5)
                .padding(.top, 10)
            switch phase {
            case .building:  buildingContent
            case .ready:     readyContent
            case .empty:     emptyContent
            case .error:     errorContent
            case .configure: EmptyView()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 34)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        .presentationDetents([.medium])
    }

    private var buildingContent: some View {
        VStack(spacing: 14) {
            ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                .tint(Color.accentColor)
            Text("Building your file… \(progress.done) of \(progress.total)")
                .font(.system(size: 14, weight: .semibold))
                .monospacedDigit()
            Button("Cancel") { cancelExport() }
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 20)
    }

    @ViewBuilder
    private var readyContent: some View {
        if let file {
            VStack(spacing: 16) {
                ZStack {
                    Circle().fill(successGreen.opacity(0.12)).frame(width: 62, height: 62)
                    Image(systemName: "checkmark")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(successGreen)
                }
                .padding(.bottom, 8)

                Text("Export ready").font(.system(size: 22, weight: .bold))
                Text(readySubtitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 270)

                fileCard(file)

                VStack(spacing: 10) {
                    ShareLink(item: file.url) {
                        Text("Share")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 17)
                            .background(RoundedRectangle(cornerRadius: 16).fill(Color.accentColor))
                    }
                    Button { showFileExporter = true } label: {
                        Text("Save to Files")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemFill)))
                    }
                }
                .buttonStyle(.plain)

                Text("The file is built on your device. Nothing is uploaded.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var readySubtitle: String {
        let shape = granularity == .session ? "one row each" : "grouped by day and category"
        return "\(sessionsWord(sessionCount)) from \(exportRangeLabel(range)), \(shape)."
    }

    private func fileCard(_ file: ExportedFile) -> some View {
        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(successGreen.opacity(0.12))
                RoundedRectangle(cornerRadius: 6).strokeBorder(successGreen.opacity(0.35), lineWidth: 1.5)
                Text("CSV").font(.system(size: 10, weight: .bold)).foregroundStyle(successGreen)
            }
            .frame(width: 38, height: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(file.name)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("\(formatBytes(file.bytes)) · UTF-8 · comma-separated")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color(.secondarySystemGroupedBackground)))
    }

    private var emptyContent: some View {
        VStack(spacing: 10) {
            Circle()
                .strokeBorder(style: StrokeStyle(lineWidth: 10, dash: [5, 5]))
                .foregroundStyle(Color(.systemGray4).opacity(0.7))
                .frame(width: 52, height: 52)
                .padding(.bottom, 6)
            Text("Nothing in this range").font(.system(size: 16, weight: .bold))
            Text("No sessions between \(exportRangeLabel(range)). Widen the range and try again.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 240)
            Button("Change range") {
                showSheet = false
                phase = .configure
            }
            .font(.system(size: 14, weight: .semibold))
        }
        .padding(.vertical, 16)
    }

    private var errorContent: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 30))
                .foregroundStyle(.orange)
            Text("Couldn’t write the file").font(.system(size: 18, weight: .bold))
            Text("Your settings are kept. Try again, or free up some space first.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 250)
            Button("Retry") { startExport() }
                .font(.system(size: 16, weight: .semibold))
        }
        .padding(.vertical, 16)
    }

    // MARK: Building

    private func startExport() {
        guard sessionCount > 0 else {
            phase = .empty
            showSheet = true
            return
        }
        let snapshot = rows
        let currentConfig = config
        phase = .building
        progress = (0, exportRowCount(snapshot, granularity: granularity))

        // Only surface the progress sheet if the build is slow enough to notice.
        let reveal = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            if phase == .building { showSheet = true }
        }

        buildTask = Task { @MainActor in
            let result = await buildCSV(rows: snapshot, config: currentConfig) { done, total in
                progress = (done, total)
            }
            reveal.cancel()
            guard let result else { return }
            do {
                let name = exportFilename()
                let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
                try result.data.write(to: url, options: .atomic)
                file = ExportedFile(url: url, name: name, bytes: result.data.count, data: result.data)
                phase = .ready
                showSheet = true
            } catch {
                phase = .error
                showSheet = true
            }
        }
    }

    private func cancelExport() {
        buildTask?.cancel()
        buildTask = nil
        showSheet = false
        phase = .configure
    }
}

#Preview {
    NavigationStack {
        ExportView()
    }
    .modelContainer(previewContainer)
}
