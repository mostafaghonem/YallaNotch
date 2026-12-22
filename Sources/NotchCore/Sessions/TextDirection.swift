public enum TextDirection {
    /// The direction of the first letter that has one, as for a paragraph.
    public static func isRightToLeft(_ text: String) -> Bool {
        guard let first = text.unicodeScalars.first(where: { $0.properties.isAlphabetic }) else { return false }
        return switch first.value {
        // Hebrew, Arabic, Syriac, Thaana, N'Ko and their presentation forms.
        case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF, 0x10800...0x10FFF, 0x1E800...0x1EFFF: true
        default: false
        }
    }
}
