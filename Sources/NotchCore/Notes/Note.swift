import Foundation

/// The colour of a note. A colour this version does not know reads as yellow, so that a file
/// written by a newer version still opens.
public enum NoteColour: String, Codable, CaseIterable, Sendable {
    case yellow, green, orange, pink, purple, blue

    public init(from decoder: any Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        self = NoteColour(rawValue: name) ?? .yellow
    }
}

public struct Note: Codable, Identifiable, Equatable, Sendable {
    public static let longestText = 20_000
    /// Longest title, in characters.
    private static let longestTitle = 40

    public let id: UUID
    public internal(set) var text: String
    public internal(set) var colour: NoteColour
    public let createdAt: Date
    public internal(set) var changedAt: Date

    /// The first line with something on it. Empty lines are skipped, because a note often starts
    /// with them.
    public var title: String? {
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            // The cut can leave a space at its end.
            return String(trimmed.prefix(Self.longestTitle)).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    init(
        id: UUID = UUID(), text: String, colour: NoteColour, createdAt: Date, changedAt: Date
    ) {
        self.id = id
        self.text = text
        self.colour = colour
        self.createdAt = createdAt
        self.changedAt = changedAt
    }
}
