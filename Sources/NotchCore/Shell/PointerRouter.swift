import CoreGraphics

/// Turns pointer samples into the events of one surface, and decides whether its panel takes the mouse.
/// Keep one per panel, and route a new sample whenever the pointer moves or the hit region changes.
public struct PointerRouter: Equatable, Sendable {
    public struct Sample: Equatable, Sendable {
        public let location: CGPoint
        public let isButtonDown: Bool
        public let isFileDrag: Bool
        /// This sample is the primary button going down.
        public let isClick: Bool

        public init(location: CGPoint, isButtonDown: Bool, isFileDrag: Bool, isClick: Bool) {
            self.location = location
            self.isButtonDown = isButtonDown
            self.isFileDrag = isFileDrag
            self.isClick = isClick
        }
    }

    public struct Output: Equatable, Sendable {
        public let events: [PresentationMachine.Event]
        public let ignoresMouse: Bool

        public init(events: [PresentationMachine.Event], ignoresMouse: Bool) {
            self.events = events
            self.ignoresMouse = ignoresMouse
        }
    }

    private var isInside = false
    private var isFileDragInside = false
    private var previousLocation: CGPoint?

    public init() {}

    public mutating func route(_ sample: Sample, region: HitRegion) -> Output {
        let dragging = sample.isFileDrag && sample.isButtonDown
        // A region that grows over a resting pointer does not take it: only a move, click or drag does.
        let resting = !isInside && sample.location == previousLocation && !sample.isClick && !dragging
        let inside = !resting && region.contains(sample.location)
        var events: [PresentationMachine.Event] = []

        if inside != isInside {
            events.append(inside ? .pointerEntered : .pointerExited)
        }
        if inside {
            if sample.isClick { events.append(.clicked) }
            if dragging && !isFileDragInside { events.append(.fileDragEntered) }
        } else if dragging && isFileDragInside {
            // Only while still dragging: after a drop there is no drag left to exit.
            events.append(.fileDragExited)
        }

        isInside = inside
        isFileDragInside = inside && dragging
        previousLocation = sample.location
        // The mouse is taken only while the pointer is in the region now, never left over from before.
        return Output(events: events, ignoresMouse: !inside)
    }
}

/// Tells whether the current mouse drag carries files, from the drag pasteboard's change count and types.
/// The pasteboard keeps the last drag's content, so only a change since the button went down counts.
public struct FileDragDetector: Sendable {
    private var baseline: Int
    private var checked: (changeCount: Int, hasFiles: Bool)?

    public init(changeCount: Int) {
        baseline = changeCount
    }

    public mutating func mouseDown(changeCount: Int) {
        baseline = changeCount
        checked = nil
    }

    /// `hasFiles` is asked once for each new change count.
    public mutating func isFileDrag(changeCount: Int, isButtonDown: Bool, hasFiles: () -> Bool) -> Bool {
        guard isButtonDown, changeCount != baseline else { return false }
        if let checked, checked.changeCount == changeCount { return checked.hasFiles }
        let result = hasFiles()
        checked = (changeCount, result)
        return result
    }
}
