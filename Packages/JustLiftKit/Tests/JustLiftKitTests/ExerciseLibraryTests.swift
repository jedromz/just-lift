import Testing
@testable import JustLiftKit

@Suite("AC-2 Exercise library")
struct ExerciseLibraryTests {
    @Test("AC-2 contains 8-12 predefined exercises")
    func count() {
        #expect((8...12).contains(ExerciseLibrary.all.count))
    }

    @Test("AC-2 ids are unique, non-empty, stable slugs")
    func uniqueIDs() {
        let ids = ExerciseLibrary.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(ids.allSatisfy { !$0.isEmpty && $0 == $0.lowercased() && !$0.contains(" ") })
    }

    @Test("AC-2 names are unique and non-empty")
    func uniqueNames() {
        let names = ExerciseLibrary.all.map(\.name)
        #expect(Set(names).count == names.count)
        #expect(names.allSatisfy { !$0.isEmpty })
    }

    @Test("AC-2 contains the common lifts", arguments: ["Squat", "Bench Press", "Deadlift", "Overhead Press", "Barbell Row", "Pull-up"])
    func containsCommonLift(name: String) {
        #expect(ExerciseLibrary.all.contains { $0.name == name })
    }

    @Test("AC-2 lookup by id")
    func lookup() {
        #expect(ExerciseLibrary.exercise(id: "squat")?.name == "Squat")
        #expect(ExerciseLibrary.exercise(id: "bench-press")?.equipment == .barbell)
        #expect(ExerciseLibrary.exercise(id: "unknown") == nil)
    }

    @Test("AC-2 alphabetical listing contains every exercise in name order")
    func alphabetical() {
        let names = ExerciseLibrary.alphabetical.map(\.name)
        #expect(names.count == ExerciseLibrary.all.count)
        #expect(names == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }
}
