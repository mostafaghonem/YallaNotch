/// Which displays get a panel.
public enum DisplayChoice {
    /// `displays` in screen order, the main one first. With "all displays" off it is the built-in
    /// one, or the main one while there is none, as with the lid closed.
    public static func shown<Display>(
        _ displays: [Display], showsOnAll: Bool, isBuiltIn: (Display) -> Bool
    ) -> [Display] {
        guard !showsOnAll else { return displays }
        return (displays.first(where: isBuiltIn) ?? displays.first).map { [$0] } ?? []
    }
}
