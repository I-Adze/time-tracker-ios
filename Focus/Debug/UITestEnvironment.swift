//
//  UITestEnvironment.swift
//  Focus
//
//  DEBUG only. Launch with `-uiTesting` to run against a throwaway store and
//  separate preferences, so UI tests never touch real sessions.
//
//  -uiTesting             start from an empty store
//  -uiTestingKeepData     with -uiTesting: keep the last launch's data, for relaunch checks
//  -uiTestingSeedTags     add the Work and Study tags
//  -uiTestingSeedSession  add those tags and a Work session today, 00:00–00:45
//

#if DEBUG
import SwiftData
import SwiftUI

extension View {
    @ViewBuilder
    func uiTestEnvironment() -> some View {
        if let environment = UITestEnvironment.current {
            modelContainer(environment.container)
                .defaultAppStorage(environment.defaults)
        } else {
            self
        }
    }
}

@MainActor
private struct UITestEnvironment {
    let container: ModelContainer
    let defaults: UserDefaults

    static let current: UITestEnvironment? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTesting") else { return nil }

        let suite = "adze.Focus.uiTesting"
        let folder = URL.temporaryDirectory.appending(path: "UITesting", directoryHint: .isDirectory)
        let keepData = arguments.contains("-uiTestingKeepData")
        if !keepData {
            try? FileManager.default.removeItem(at: folder)
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }

        // On disk rather than in memory, so a test can relaunch and check what was saved.
        // A test run should fail loudly if any of this does.
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let container = try! ModelContainer(
            for: Session.self, TimerState.self, Settings.self, Tag.self,
            configurations: ModelConfiguration(url: folder.appending(path: "test.store"), cloudKitDatabase: .none)
        )

        let seedSession = arguments.contains("-uiTestingSeedSession")
        if !keepData, seedSession || arguments.contains("-uiTestingSeedTags") {
            let context = container.mainContext
            let work = Tag(name: "Work", colour: "blue")
            context.insert(work)
            context.insert(Tag(name: "Study", colour: "green"))
            if seedSession {
                let session = Session(
                    startDate: Calendar.current.startOfDay(for: Date()), tag: work, duration: 45 * 60
                )
                session.notes = "Planning"
                context.insert(session)
            }
            try! context.save()
        }
        return UITestEnvironment(container: container, defaults: UserDefaults(suiteName: suite)!)
    }()
}
#endif
