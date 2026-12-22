import Foundation

/// Decides when the surface is expanded. The caller schedules a `deadlineReached` for `deadline`.
public struct PresentationMachine: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        case pointerEntered, pointerExited, clicked, fileDragEntered, fileDragExited, escape
        case setPinned(Bool)
        case deadlineReached
        /// A text input of the open surface has the keyboard, and holds the surface open.
        case editingBegan
        /// The user gave up what was being typed. The panel keeps the keyboard, so that a second
        /// Escape reaches it.
        case editingCancelled
        /// The panel no longer has the keyboard.
        case keyboardLost
    }

    public private(set) var isExpanded = false
    /// When the pending open (if closed) or close (if expanded) happens.
    public private(set) var deadline: Date?
    public var opensOnHover: Bool {
        didSet {
            if !opensOnHover && !isExpanded { deadline = nil }
        }
    }

    private var isPointerInside = false
    private var isFileDragInside = false
    private var isPinned = false
    private var isEditing = false

    public init(opensOnHover: Bool = true) {
        self.opensOnHover = opensOnHover
    }

    public mutating func handle(_ event: Event, now: Date) {
        switch event {
        case .pointerEntered:
            guard !isPointerInside else { return }
            isPointerInside = true
            if isExpanded {
                deadline = nil
            } else if opensOnHover {
                deadline = now.addingTimeInterval(0.15)
            }
        case .pointerExited:
            isPointerInside = false
            // A drop may send no `fileDragExited`.
            isFileDragInside = false
            if isExpanded {
                scheduleClose(now: now)
            } else {
                deadline = nil
            }
        case .clicked:
            guard !isExpanded else { return }
            isPointerInside = true
            open()
        case .fileDragEntered:
            isFileDragInside = true
            open()
        case .fileDragExited:
            isFileDragInside = false
            // A drop leaves the pointer inside, and must not close the surface.
            if isExpanded && !isPointerInside { scheduleClose(now: now) }
        case .escape:
            isExpanded = false
            isEditing = false
            deadline = nil
        case .setPinned(let pinned):
            guard pinned != isPinned else { return }
            isPinned = pinned
            guard isExpanded else { return }
            if pinned {
                deadline = nil
            } else if !isPointerInside && !isFileDragInside {
                scheduleClose(now: now)
            }
        case .editingBegan:
            guard isExpanded else { return }
            isEditing = true
            deadline = nil
        case .editingCancelled:
            isEditing = false
        case .keyboardLost:
            isEditing = false
            if isExpanded && !isPointerInside && !isFileDragInside { scheduleClose(now: now) }
        case .deadlineReached:
            guard let deadline, now >= deadline else { return }
            self.deadline = nil
            isExpanded.toggle()
        }
    }

    private mutating func open() {
        isExpanded = true
        deadline = nil
    }

    private mutating func scheduleClose(now: Date) {
        guard !isPinned, !isEditing, deadline == nil else { return }
        deadline = now.addingTimeInterval(0.35)
    }
}
