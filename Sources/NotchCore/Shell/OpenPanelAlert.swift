extension NotchAlert {
    /// In the open panel an alert is a button only when there is something for it to do.
    public var takesClickInOpenPanel: Bool {
        handlesClick || tab != nil
    }
}

/// What a click does to an alert that stands in the open panel. Unless ignored, the alert goes.
public enum OpenAlertClick: Equatable, Sendable {
    /// A module did what the alert offered.
    case dealtWith
    case selectTab(ModuleID)
    case ignored

    public init(_ alert: NotchAlert, moduleDealtWithIt: Bool) {
        self = moduleDealtWithIt ? .dealtWith : alert.tab.map(Self.selectTab) ?? .ignored
    }
}

/// Whether a press on the open alert's button counts. The press that opened the panel does not: it
/// is heard before the button can be there, and may come up over it.
public struct AlertPressGate: Equatable, Sendable {
    public private(set) var lets = true

    public init() {}

    /// Call for every press, with the surface as it was when the button went down.
    public mutating func pressBegan(surfaceWasExpanded: Bool) {
        lets = surfaceWasExpanded
    }
}
