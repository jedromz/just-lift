import Foundation

/// The main tabs, in display order (AC-1).
public enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case workout
    case history
    case progress

    /// Selected when the app launches (AC-1).
    public static let initial: AppTab = .workout

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .workout: "Workout"
        case .history: "History"
        case .progress: "Progress"
        }
    }

    public var systemImage: String {
        switch self {
        case .workout: "figure.strengthtraining.traditional"
        case .history: "clock.arrow.circlepath"
        case .progress: "chart.line.uptrend.xyaxis"
        }
    }
}
