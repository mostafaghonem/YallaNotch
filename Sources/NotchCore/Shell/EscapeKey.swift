/// Who gets the Escape key that reaches an open panel.
public enum EscapeKey {
    public enum Action: Equatable, Sendable {
        case closeSurface
        /// The field being typed into, and so the input method first.
        case passToField
        /// What the tab has open over itself, such as a month of days.
        case closeInTab
        case ignore
    }

    public static func action(isEditing: Bool, isRepeat: Bool, isTabHoldingIt: Bool) -> Action {
        if isEditing { return .passToField }
        if isRepeat { return .ignore }
        return isTabHoldingIt ? .closeInTab : .closeSurface
    }
}
