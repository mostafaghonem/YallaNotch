/// Which way a line of text runs, by its first letter with a direction (rules P2 and P3 of the
/// Unicode bidirectional algorithm).
public enum TextDirection: Equatable, Sendable {
    case leftToRight, rightToLeft

    /// Nil when nothing in the text has a direction, such as a number.
    public static func of(_ text: String) -> TextDirection? {
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x200E: return .leftToRight
            case 0x200F, 0x061C: return .rightToLeft
            default: break
            }
            guard scalar.properties.isAlphabetic else { continue }
            return isRightToLeft(scalar.value) ? .rightToLeft : .leftToRight
        }
        return nil
    }

    /// The blocks of Hebrew, Arabic, Syriac, Thaana and the other scripts written from the right.
    private static func isRightToLeft(_ value: UInt32) -> Bool {
        switch value {
        case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF, 0x10800...0x10FFF, 0x1E800...0x1EFFF: true
        default: false
        }
    }
}
