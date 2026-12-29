import Testing
@testable import JustLiftUI

@Suite("AC-1 Main tabs")
struct AppTabTests {
    @Test("AC-1 three tabs in order: Workout, History, Progress")
    func order() {
        #expect(AppTab.allCases == [.workout, .history, .progress])
        #expect(AppTab.allCases.map(\.title) == ["Workout", "History", "Progress"])
    }

    @Test("AC-1 Workout is selected by default")
    func initialSelection() {
        #expect(AppTab.initial == .workout)
    }

    @Test("AC-1 every tab has a distinct symbol and stable raw value")
    func symbols() {
        #expect(Set(AppTab.allCases.map(\.systemImage)).count == 3)
        #expect(AppTab(rawValue: "history") == .history)
        #expect(AppTab.allCases.map(\.id) == ["workout", "history", "progress"])
    }
}
