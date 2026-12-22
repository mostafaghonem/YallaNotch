import Foundation

/// The colour of the calendar an event is in, as sRGB components.
public struct CalendarColour: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

/// What the app knows about one occurrence of an event.
public struct CalendarEvent: Identifiable, Equatable, Sendable {
    /// Unique to the occurrence: every repeat of an event has its own.
    public let id: String
    /// May be empty.
    public let title: String
    public let start: Date
    public let end: Date
    public let isAllDay: Bool
    public let isDeclined: Bool
    public let colour: CalendarColour

    public init(
        id: String, title: String, start: Date, end: Date, isAllDay: Bool, isDeclined: Bool, colour: CalendarColour
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.isDeclined = isDeclined
        self.colour = colour
    }
}
