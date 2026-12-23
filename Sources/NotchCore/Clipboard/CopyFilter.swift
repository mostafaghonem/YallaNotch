/// Which clipboard changes may be taken, by the types alone, before anything is read.
public enum CopyFilter {
    /// Larger pictures and texts are refused, so the history can hold many of the rest.
    public static let longestEntry = 10 * 1024 * 1024

    public static func allows(_ glance: LinkWatch.Glance) -> Bool {
        guard glance.itemCount == 1 else { return false }
        let readable = LinkWatch.textTypes.union(ClipboardEntry.pictureTypes)
        guard glance.types.contains(where: readable.contains) else { return false }
        // Pictures are in the link watch's blocked types, but they are what this history takes.
        let refused = LinkWatch.blockedTypes.subtracting(ClipboardEntry.pictureTypes)
        return !glance.types.contains(where: refused.contains)
    }
}
