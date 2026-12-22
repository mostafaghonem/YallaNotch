/// How large to decode a picture that fills a square.
public enum ArtworkSize {
    /// A picture more stretched than this is cut to its middle anyway, and may be a little soft.
    private static let widest = 4

    /// The length in pixels of the longer side at which the shorter one is `side`, without
    /// enlarging the picture.
    public static func longestSide(width: Int, height: Int, filling side: Int) -> Int {
        let short = min(width, height)
        let long = max(width, height)
        guard short > 0 else { return side }
        let needed = (side * long + short - 1) / short
        return min(needed, long, side * widest)
    }
}
