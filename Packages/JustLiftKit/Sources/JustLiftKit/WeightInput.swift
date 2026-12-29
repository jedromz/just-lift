import Foundation

/// Parsing of the text typed into the weight and reps fields (AC-5, AC-16).
public enum WeightInput {
    /// Parses a decimal weight. Accepts both "." and "," (and the locale's separator) as decimal separator.
    /// Returns nil for empty or malformed text. Range checks are left to `SetRules`.
    public static func parse(_ text: String, locale: Locale = .current) -> Double? {
        var normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let separator = locale.decimalSeparator, separator != "." {
            normalized = normalized.replacingOccurrences(of: separator, with: ".")
        }
        normalized = normalized.replacingOccurrences(of: ",", with: ".")
        let isNegative = normalized.hasPrefix("-")
        let body = isNegative ? normalized.dropFirst() : Substring(normalized)
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2,
              parts.allSatisfy({ $0.allSatisfy(\.isASCIIDigit) }),
              parts.contains(where: { !$0.isEmpty })
        else { return nil }
        let integer = parts[0].isEmpty ? "0" : String(parts[0])
        let fraction = parts.count == 2 && !parts[1].isEmpty ? String(parts[1]) : "0"
        return Double("\(isNegative ? "-" : "")\(integer).\(fraction)")
    }

    /// Parses an integer number of repetitions; nil for empty or non-digit text.
    public static func parseReps(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 6, trimmed.allSatisfy(\.isASCIIDigit) else { return nil }
        return Int(trimmed)
    }

    /// Parses and validates both fields; weight errors are reported first.
    public static func validate(
        weightText: String, repsText: String, locale: Locale = .current
    ) throws(WorkoutError) -> (weightKg: Double, reps: Int) {
        guard let weight = parse(weightText, locale: locale) else { throw .invalidWeight }
        guard let reps = parseReps(repsText) else {
            guard SetRules.weightRange.contains(weight) else { throw .invalidWeight }
            throw .invalidReps
        }
        try SetRules.validate(weightKg: weight, reps: reps)
        return (weight, reps)
    }

    /// Text for a weight field: at most one decimal, no grouping, locale decimal separator.
    public static func text(forWeight kg: Double, locale: Locale = .current) -> String {
        kg.formatted(.number.precision(.fractionLength(0...1)).grouping(.never).locale(locale))
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
