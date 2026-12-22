public enum ModuleID: String, CaseIterable, Codable, Sendable {
    case home, music, timer, calendar, tray, camera, battery, tasks, prayer, sessions, links

    /// The tabs the user can hide: every one but Home. The battery and the links have no tab.
    public static let hideableTabs: [ModuleID] = [
        .music, .timer, .calendar, .tray, .camera, .tasks, .prayer, .sessions,
    ]
}
