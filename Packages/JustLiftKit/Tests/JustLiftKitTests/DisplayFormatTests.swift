import Foundation
import Testing
@testable import JustLiftKit

@Suite("AC-13 AC-14 Display formatting")
struct DisplayFormatTests {
    private let locale = Locale(identifier: "en_US")

    @Test("AC-13 weights show at most one decimal without a trailing .0")
    func weight() {
        #expect(DisplayFormat.weight(100, locale: locale) == "100 kg")
        #expect(DisplayFormat.weight(82.5, locale: locale) == "82.5 kg")
        #expect(DisplayFormat.weight(116.66, locale: locale) == "116.7 kg")
        #expect(DisplayFormat.weight(0, locale: locale) == "0 kg")
    }

    @Test("AC-13 volume is grouped by locale")
    func volume() {
        #expect(DisplayFormat.volume(6250, locale: locale) == "6,250 kg")
        #expect(DisplayFormat.volume(6250, locale: Locale(identifier: "de_DE")) == "6.250 kg")
    }

    @Test("AC-13 duration in hours and minutes")
    func duration() {
        let short = DisplayFormat.duration(52 * 60 + 40, locale: locale)
        #expect(short.contains("52"))
        #expect(short.contains("min"))
        #expect(!short.contains("53"))
        let long = DisplayFormat.duration(65 * 60, locale: locale)
        #expect(long.contains("1"))
        #expect(long.contains("5"))
        #expect(long.contains("hr"))
        #expect(DisplayFormat.duration(-10, locale: locale).contains("0"))
    }

    @Test("AC-13 counts are pluralised")
    func counts() {
        #expect(DisplayFormat.exerciseCount(1, locale: locale) == "1 exercise")
        #expect(DisplayFormat.exerciseCount(4, locale: locale) == "4 exercises")
        #expect(DisplayFormat.setCount(1, locale: locale) == "1 set")
        #expect(DisplayFormat.setCount(3, locale: locale) == "3 sets")
    }

    @Test("AC-13 set description and spoken form")
    func set() {
        #expect(DisplayFormat.set(number: 3, weightKg: 100, reps: 5, locale: locale) == "Set 3: 100 kg × 5")
        #expect(DisplayFormat.spokenSet(number: 3, weightKg: 100, reps: 5, locale: locale) == "Set 3, 100 kilograms, 5 reps")
        #expect(DisplayFormat.spokenSet(number: 1, weightKg: 0, reps: 1, locale: locale) == "Set 1, 0 kilograms, 1 rep")
    }
}
