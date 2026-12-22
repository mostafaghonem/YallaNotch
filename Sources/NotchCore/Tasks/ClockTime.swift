import Foundation

/// A time of day as a person says it ("3 o'clock"), without a date or a zone.
public struct ClockTime: Codable, Hashable, Comparable, Sendable {
    public let hour: Int
    public let minute: Int

    /// `nil` outside 0...23 and 0...59.
    public init?(hour: Int, minute: Int) {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    /// Any number of minutes, taken round the clock, so it cannot fail.
    init(minutesAfterMidnight minutes: Int) {
        let day = 24 * 60
        let total = (minutes % day + day) % day
        hour = total / 60
        minute = total % 60
    }

    /// Decoding goes through `init?`, so a stored value outside the day is rejected, not kept.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let hour = try values.decode(Int.self, forKey: .hour)
        let minute = try values.decode(Int.self, forKey: .minute)
        guard let time = ClockTime(hour: hour, minute: minute) else {
            throw DecodingError.dataCorruptedError(
                forKey: .hour, in: values, debugDescription: "\(hour):\(minute) is not a time of day")
        }
        self = time
    }

    public static func < (lhs: ClockTime, rhs: ClockTime) -> Bool {
        (lhs.hour, lhs.minute) < (rhs.hour, rhs.minute)
    }

    private enum CodingKeys: String, CodingKey {
        case hour, minute
    }
}
