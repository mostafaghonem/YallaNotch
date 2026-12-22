/// Which tab the surface opens on.
public enum TabMemory {
    /// The last tab, except the camera: hovering must never switch it on, so only a click shows it.
    public static func tab(_ selected: ModuleID, wasExpanded: Bool, isExpanded: Bool) -> ModuleID {
        !wasExpanded && isExpanded && selected == .camera ? .home : selected
    }
}
