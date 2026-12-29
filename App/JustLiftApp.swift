import JustLiftKit
import JustLiftUI
import SwiftData
import SwiftUI

/// Thin app target: builds the on-device store and the workout session, then shows the tabs.
@main
struct JustLiftApp: App {
    private let container: ModelContainer
    @State private var session: WorkoutSession

    init() {
        let container: ModelContainer
        do {
            container = try WorkoutStore.makeContainer()
        } catch {
            fatalError("Could not open the workout store: \(error)")
        }
        self.container = container
        _session = State(initialValue: WorkoutSession(store: WorkoutStore(context: container.mainContext)))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
        }
        .modelContainer(container)
    }
}
