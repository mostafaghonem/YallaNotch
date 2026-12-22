/// Who gets the Escape key that reaches an open panel.
public enum EscapeKey {
    public enum Action: Equatable, Sendable {
        case closeSurface
        /// The field being typed into, and so the input method first.
        case passToField
        case ignore
    }

    public static func action(isEditing: Bool, isRepeat: Bool) -> Action {
        if isEditing { return .passToField }
        return isRepeat ? .ignore : .closeSurface
    }
}
