/// The tiles, in the order they are shown.
public enum QuickTile: String, CaseIterable, Sendable {
    case keepAwake, darkMode, muteSound, muteMicrophone, hideDock
    case screenshot, displayOff, screenSaver

    /// The tiles that do something once and have no state.
    public var action: QuickAction? {
        switch self {
        case .screenshot: .screenshot
        case .displayOff: .displayOff
        case .screenSaver: .screenSaver
        case .keepAwake, .darkMode, .muteSound, .muteMicrophone, .hideDock: nil
        }
    }

    /// The setting that System Events changes for this tile.
    public var desktopSetting: DesktopSetting? {
        switch self {
        case .darkMode: .darkMode
        case .hideDock: .dockAutohide
        default: nil
        }
    }

    var soundSide: SoundSide? {
        switch self {
        case .muteSound: .output
        case .muteMicrophone: .input
        default: nil
        }
    }
}

public enum QuickAction: String, CaseIterable, Sendable {
    case screenshot, displayOff, screenSaver
}

/// Does what an action tile says.
@MainActor
public protocol QuickActions: AnyObject {
    func run(_ action: QuickAction)
}

/// The state of a switch as the system last gave it.
public enum ToggleReading: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case noOutput, noMicrophone
        /// There is a microphone with neither a mute switch nor a level to set.
        case cannotMute
    }

    /// Not read yet, or the system does not say.
    case unknown
    case off, on
    case unavailable(Reason)

    public init(_ isOn: Bool?) {
        switch isOn {
        case true?: self = .on
        case false?: self = .off
        case nil: self = .unknown
        }
    }

    public var isOn: Bool? {
        switch self {
        case .on: true
        case .off: false
        case .unknown, .unavailable: nil
        }
    }
}

/// What a tile says about the last click.
public enum TileNote: Equatable, Sendable {
    case didNotTake
    /// System Events may not be controlled.
    case refused
    /// System Events did not answer in time, perhaps because macOS is still asking.
    case noAnswer
}
