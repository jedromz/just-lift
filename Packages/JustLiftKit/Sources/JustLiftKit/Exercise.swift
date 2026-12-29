import Foundation

/// The kind of equipment an exercise uses.
public enum Equipment: String, Sendable, Hashable, CaseIterable {
    case barbell
    case dumbbell
    case bodyweight
}

/// An entry of the fixed exercise library (AC-2).
public struct Exercise: Identifiable, Hashable, Sendable {
    /// Stable slug, e.g. `"bench-press"`. Persisted with completed sets; never change it.
    public let id: String
    public let name: String
    public let equipment: Equipment

    public init(id: String, name: String, equipment: Equipment) {
        self.id = id
        self.name = name
        self.equipment = equipment
    }
}
