/// Which tab the surface opens on.
public enum TabMemory {
    /// The last tab, except the camera: hovering must never switch it on, so only a click shows it.
    public static func tab(_ selected: ModuleID, wasExpanded: Bool, isExpanded: Bool) -> ModuleID {
        !wasExpanded && isExpanded && selected == .camera ? .home : selected
    }

    /// Home stands in for a tab that is not there, such as a hidden one.
    public static func shown(_ selected: ModuleID, offered: [ModuleID]) -> ModuleID {
        offered.contains(selected) ? selected : .home
    }
}
