import Foundation

/// The live activities that can occupy the pill. Declaration order is priority.
public enum PillKind: String, CaseIterable, Codable, Sendable {
    case timer, prayer, music
}

public struct PillCandidate: Equatable, Sendable {
    public let kind: PillKind
    public let activatedAt: Date

    public init(kind: PillKind, activatedAt: Date) {
        self.kind = kind
        self.activatedAt = activatedAt
    }
}

public enum PillResolver {
    public static func resolve(_ c: [PillCandidate], disabled: Set<PillKind>) -> PillKind? {
        PillKind.allCases.first { kind in
            !disabled.contains(kind) && c.contains { $0.kind == kind }
        }
    }
}
