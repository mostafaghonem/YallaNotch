public enum ModuleID: String, CaseIterable, Codable, Sendable {
    case home, music, timer, calendar, tray, camera, battery, tasks, prayer, sessions, links
    case clipboard, notes, quickSettings

    /// The tabs the user can hide: every one but Home. The battery and the links have no tab.
    /// In the order of the tabs.
    public static let hideableTabs: [ModuleID] = [
        .music, .timer, .calendar, .tasks, .prayer, .tray, .clipboard, .notes, .camera, .sessions, .quickSettings,
    ]
}
