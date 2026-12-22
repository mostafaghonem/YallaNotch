import Foundation

/// A city whose prayer times are calculated from its centre and its time zone.
public struct PrayerCity: Identifiable, Hashable, Sendable {
    public let id: String
    /// ISO 3166 country code, such as "EG".
    public let country: String
    public let latitude, longitude: Double
    /// An IANA identifier, such as "Africa/Cairo".
    public let timeZoneID: String

    public init(id: String, country: String, latitude: Double, longitude: Double, timeZoneID: String) {
        self.id = id
        self.country = country
        self.latitude = latitude
        self.longitude = longitude
        self.timeZoneID = timeZoneID
    }

    /// Whether this city's clocks and those of `zone` read differently at that moment.
    public func keepsAnotherTime(than zone: TimeZone, at moment: Date) -> Bool {
        timeZone.secondsFromGMT(for: moment) != zone.secondsFromGMT(for: moment)
    }

    /// Falls back to GMT rather than crashing when the system has no such zone; a test checks that every zone exists.
    public var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .gmt }

    public static let cairo = PrayerCity(
        id: "cairo", country: "EG", latitude: 30.0444, longitude: 31.2357, timeZoneID: "Africa/Cairo")

    /// Egypt, then the Arab world, then the rest, in the order the app lists them.
    public static let all: [PrayerCity] = [
        cairo,
        PrayerCity(id: "giza", country: "EG", latitude: 30.0131, longitude: 31.2089, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "alexandria", country: "EG", latitude: 31.2001, longitude: 29.9187, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "port-said", country: "EG", latitude: 31.2653, longitude: 32.3019, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "suez", country: "EG", latitude: 29.9668, longitude: 32.5498, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "ismailia", country: "EG", latitude: 30.5965, longitude: 32.2715, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "damietta", country: "EG", latitude: 31.4165, longitude: 31.8133, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "mansoura", country: "EG", latitude: 31.0409, longitude: 31.3785, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "tanta", country: "EG", latitude: 30.7865, longitude: 31.0004, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "zagazig", country: "EG", latitude: 30.5877, longitude: 31.5020, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "banha", country: "EG", latitude: 30.4661, longitude: 31.1848, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "shibin-el-kom", country: "EG", latitude: 30.5496, longitude: 31.0118, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "kafr-el-sheikh", country: "EG", latitude: 31.1107, longitude: 30.9388, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "damanhur", country: "EG", latitude: 31.0341, longitude: 30.4682, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "marsa-matrouh", country: "EG", latitude: 31.3543, longitude: 27.2373, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "faiyum", country: "EG", latitude: 29.3084, longitude: 30.8428, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "beni-suef", country: "EG", latitude: 29.0661, longitude: 31.0994, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "minya", country: "EG", latitude: 28.0871, longitude: 30.7618, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "asyut", country: "EG", latitude: 27.1801, longitude: 31.1837, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "sohag", country: "EG", latitude: 26.5569, longitude: 31.6948, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "qena", country: "EG", latitude: 26.1551, longitude: 32.7160, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "luxor", country: "EG", latitude: 25.6872, longitude: 32.6396, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "aswan", country: "EG", latitude: 24.0889, longitude: 32.8998, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "hurghada", country: "EG", latitude: 27.2579, longitude: 33.8116, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "sharm-el-sheikh", country: "EG", latitude: 27.9158, longitude: 34.3300, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "arish", country: "EG", latitude: 31.1313, longitude: 33.7984, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "kharga", country: "EG", latitude: 25.4483, longitude: 30.5469, timeZoneID: "Africa/Cairo"),
        PrayerCity(id: "mecca", country: "SA", latitude: 21.4225, longitude: 39.8262, timeZoneID: "Asia/Riyadh"),
        PrayerCity(id: "medina", country: "SA", latitude: 24.4672, longitude: 39.6112, timeZoneID: "Asia/Riyadh"),
        PrayerCity(id: "riyadh", country: "SA", latitude: 24.7136, longitude: 46.6753, timeZoneID: "Asia/Riyadh"),
        PrayerCity(id: "jeddah", country: "SA", latitude: 21.4858, longitude: 39.1925, timeZoneID: "Asia/Riyadh"),
        PrayerCity(id: "dammam", country: "SA", latitude: 26.4207, longitude: 50.0888, timeZoneID: "Asia/Riyadh"),
        PrayerCity(id: "dubai", country: "AE", latitude: 25.2048, longitude: 55.2708, timeZoneID: "Asia/Dubai"),
        PrayerCity(id: "abu-dhabi", country: "AE", latitude: 24.4539, longitude: 54.3773, timeZoneID: "Asia/Dubai"),
        PrayerCity(id: "sharjah", country: "AE", latitude: 25.3463, longitude: 55.4209, timeZoneID: "Asia/Dubai"),
        PrayerCity(id: "doha", country: "QA", latitude: 25.2854, longitude: 51.5310, timeZoneID: "Asia/Qatar"),
        PrayerCity(id: "kuwait-city", country: "KW", latitude: 29.3759, longitude: 47.9774, timeZoneID: "Asia/Kuwait"),
        PrayerCity(id: "manama", country: "BH", latitude: 26.2285, longitude: 50.5860, timeZoneID: "Asia/Bahrain"),
        PrayerCity(id: "muscat", country: "OM", latitude: 23.5880, longitude: 58.3829, timeZoneID: "Asia/Muscat"),
        PrayerCity(id: "sanaa", country: "YE", latitude: 15.3694, longitude: 44.1910, timeZoneID: "Asia/Aden"),
        PrayerCity(id: "aden", country: "YE", latitude: 12.7855, longitude: 45.0187, timeZoneID: "Asia/Aden"),
        PrayerCity(id: "amman", country: "JO", latitude: 31.9454, longitude: 35.9284, timeZoneID: "Asia/Amman"),
        PrayerCity(id: "jerusalem", country: "PS", latitude: 31.7683, longitude: 35.2137, timeZoneID: "Asia/Jerusalem"),
        PrayerCity(id: "gaza", country: "PS", latitude: 31.5017, longitude: 34.4668, timeZoneID: "Asia/Gaza"),
        PrayerCity(id: "beirut", country: "LB", latitude: 33.8938, longitude: 35.5018, timeZoneID: "Asia/Beirut"),
        PrayerCity(id: "damascus", country: "SY", latitude: 33.5138, longitude: 36.2765, timeZoneID: "Asia/Damascus"),
        PrayerCity(id: "baghdad", country: "IQ", latitude: 33.3152, longitude: 44.3661, timeZoneID: "Asia/Baghdad"),
        PrayerCity(id: "basra", country: "IQ", latitude: 30.5081, longitude: 47.7835, timeZoneID: "Asia/Baghdad"),
        PrayerCity(id: "khartoum", country: "SD", latitude: 15.5007, longitude: 32.5599, timeZoneID: "Africa/Khartoum"),
        PrayerCity(id: "tripoli", country: "LY", latitude: 32.8872, longitude: 13.1913, timeZoneID: "Africa/Tripoli"),
        PrayerCity(id: "benghazi", country: "LY", latitude: 32.1167, longitude: 20.0667, timeZoneID: "Africa/Tripoli"),
        PrayerCity(id: "tunis", country: "TN", latitude: 36.8065, longitude: 10.1815, timeZoneID: "Africa/Tunis"),
        PrayerCity(id: "algiers", country: "DZ", latitude: 36.7538, longitude: 3.0588, timeZoneID: "Africa/Algiers"),
        PrayerCity(id: "rabat", country: "MA", latitude: 34.0209, longitude: -6.8416, timeZoneID: "Africa/Casablanca"),
        PrayerCity(id: "casablanca", country: "MA", latitude: 33.5731, longitude: -7.5898, timeZoneID: "Africa/Casablanca"),
        PrayerCity(id: "nouakchott", country: "MR", latitude: 18.0735, longitude: -15.9582, timeZoneID: "Africa/Nouakchott"),
        PrayerCity(id: "mogadishu", country: "SO", latitude: 2.0469, longitude: 45.3182, timeZoneID: "Africa/Mogadishu"),
        PrayerCity(id: "djibouti", country: "DJ", latitude: 11.5721, longitude: 43.1456, timeZoneID: "Africa/Djibouti"),
        PrayerCity(id: "istanbul", country: "TR", latitude: 41.0082, longitude: 28.9784, timeZoneID: "Europe/Istanbul"),
        PrayerCity(id: "london", country: "GB", latitude: 51.5074, longitude: -0.1278, timeZoneID: "Europe/London"),
        PrayerCity(id: "paris", country: "FR", latitude: 48.8566, longitude: 2.3522, timeZoneID: "Europe/Paris"),
        PrayerCity(id: "berlin", country: "DE", latitude: 52.5200, longitude: 13.4050, timeZoneID: "Europe/Berlin"),
        PrayerCity(id: "rome", country: "IT", latitude: 41.9028, longitude: 12.4964, timeZoneID: "Europe/Rome"),
        PrayerCity(id: "madrid", country: "ES", latitude: 40.4168, longitude: -3.7038, timeZoneID: "Europe/Madrid"),
        PrayerCity(id: "amsterdam", country: "NL", latitude: 52.3676, longitude: 4.9041, timeZoneID: "Europe/Amsterdam"),
        PrayerCity(id: "stockholm", country: "SE", latitude: 59.3293, longitude: 18.0686, timeZoneID: "Europe/Stockholm"),
        PrayerCity(id: "new-york", country: "US", latitude: 40.7128, longitude: -74.0060, timeZoneID: "America/New_York"),
        PrayerCity(id: "chicago", country: "US", latitude: 41.8781, longitude: -87.6298, timeZoneID: "America/Chicago"),
        PrayerCity(id: "los-angeles", country: "US", latitude: 34.0522, longitude: -118.2437, timeZoneID: "America/Los_Angeles"),
        PrayerCity(id: "toronto", country: "CA", latitude: 43.6532, longitude: -79.3832, timeZoneID: "America/Toronto"),
        PrayerCity(id: "sydney", country: "AU", latitude: -33.8688, longitude: 151.2093, timeZoneID: "Australia/Sydney"),
        PrayerCity(id: "kuala-lumpur", country: "MY", latitude: 3.1390, longitude: 101.6869, timeZoneID: "Asia/Kuala_Lumpur"),
        PrayerCity(id: "jakarta", country: "ID", latitude: -6.2088, longitude: 106.8456, timeZoneID: "Asia/Jakarta"),
        PrayerCity(id: "karachi", country: "PK", latitude: 24.8607, longitude: 67.0011, timeZoneID: "Asia/Karachi"),
        PrayerCity(id: "delhi", country: "IN", latitude: 28.6139, longitude: 77.2090, timeZoneID: "Asia/Kolkata"),
        PrayerCity(id: "dhaka", country: "BD", latitude: 23.8103, longitude: 90.4125, timeZoneID: "Asia/Dhaka"),
        PrayerCity(id: "lagos", country: "NG", latitude: 6.5244, longitude: 3.3792, timeZoneID: "Africa/Lagos"),
    ]

    /// The city with this id, or nil when the app does not know it.
    public static func city(id: String) -> PrayerCity? {
        all.first { $0.id == id }
    }
}
