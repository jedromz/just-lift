import Foundation

/// Locale-aware, UI-independent formatting of workout values.
public enum DisplayFormat {
    /// A number with at most one decimal and no trailing ".0", e.g. "82.5", "6,250".
    public static func number(_ value: Double, locale: Locale = .current) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    /// "82.5 kg"
    public static func weight(_ kg: Double, locale: Locale = .current) -> String {
        "\(number(kg, locale: locale)) kg"
    }

    /// "6,250 kg"
    public static func volume(_ kg: Double, locale: Locale = .current) -> String {
        "\(number(kg, locale: locale)) kg"
    }

    /// Hours and minutes, e.g. "52 min", "1 hr, 5 min". Rounded down to whole minutes.
    public static func duration(_ interval: TimeInterval, locale: Locale = .current) -> String {
        let minutes = max(0, Int(interval / 60))
        let style = Duration.UnitsFormatStyle(allowedUnits: [.hours, .minutes], width: .abbreviated)
            .locale(locale)
        return Duration.seconds(minutes * 60).formatted(style)
    }

    /// "1 exercise", "4 exercises"
    public static func exerciseCount(_ count: Int, locale: Locale = .current) -> String {
        "\(count.formatted(.number.locale(locale))) \(count == 1 ? "exercise" : "exercises")"
    }

    /// "1 set", "3 sets"
    public static func setCount(_ count: Int, locale: Locale = .current) -> String {
        "\(count.formatted(.number.locale(locale))) \(count == 1 ? "set" : "sets")"
    }

    /// "Set 3: 100 kg × 5"
    public static func set(number: Int, weightKg: Double, reps: Int, locale: Locale = .current) -> String {
        "Set \(number): \(weight(weightKg, locale: locale)) × \(reps)"
    }

    /// Spoken form for VoiceOver: "Set 3, 100 kilograms, 5 reps".
    public static func spokenSet(number: Int, weightKg: Double, reps: Int, locale: Locale = .current) -> String {
        "Set \(number), \(Self.number(weightKg, locale: locale)) kilograms, \(reps) \(reps == 1 ? "rep" : "reps")"
    }
}
