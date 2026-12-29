import Foundation

/// Validation and arithmetic rules for logged sets.
public enum SetRules {
    /// Accepted weight in kilograms (AC-5). Zero is a bodyweight set (AC-6).
    public static let weightRange: ClosedRange<Double> = 0.0...999.9
    /// Accepted repetitions (AC-5).
    public static let repsRange: ClosedRange<Int> = 1...99

    /// Throws `invalidWeight` or `invalidReps` (weight is checked first). Non-finite weights are rejected.
    public static func validate(weightKg: Double, reps: Int) throws(WorkoutError) {
        guard weightKg.isFinite, weightRange.contains(weightKg) else { throw .invalidWeight }
        guard repsRange.contains(reps) else { throw .invalidReps }
    }

    public static func isValid(weightKg: Double, reps: Int) -> Bool {
        do { try validate(weightKg: weightKg, reps: reps); return true } catch { return false }
    }
}

/// Volume of a set: weight x reps (AC-8).
public func volume(weightKg: Double, reps: Int) -> Double {
    weightKg * Double(reps)
}

/// Estimated one-rep max using the Epley formula, rounded to 0.1 kg; one rep returns the weight (AC-14).
public func estimatedOneRepMax(weightKg: Double, reps: Int) -> Double {
    guard reps > 1 else { return weightKg }
    let value = weightKg * (1 + Double(reps) / 30)
    return (value * 10).rounded() / 10
}
