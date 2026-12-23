import AppKit
import NotchCore
import Observation
import SwiftUI

/// What is playing on the Mac: a tab, a card on Home and a pill.
@Observable
final class MusicModule: NotchModule {
    /// The app that plays, when the system knows it.
    struct Source {
        let name: String
        let icon: NSImage
    }

    /// The tab's two pages.
    enum Page {
        case music, radio
    }

    let id = ModuleID.music
    let tab: ModuleTab? = ModuleTab(symbol: "music.note", titleKey: "tab.title", table: "Music", tint: .green)

    /// Nil when nothing is playing.
    private(set) var track: NowPlayingState?
    private(set) var isUnavailable = false
    private(set) var artwork: CGImage?
    /// No picture yet, and too early to say there is none.
    private(set) var isAwaitingArtwork = false
    private(set) var source: Source?
    /// Where the pointer has the progress bar, and then the new position until the stream has it.
    private(set) var scrubPosition: TimeInterval?
    /// Stored, so that the shell hears of it when the time after a pause runs out.
    private(set) var pillActivatedAt: Date?
    /// Apart from `track`, so that Home is only rebuilt when the card comes or goes.
    private var hasCard = false

    /// The page last chosen, for as long as the app runs.
    var page = Page.music
    /// The Quran radio, the tab's second page.
    let radio: RadioController

    @ObservationIgnored private let context: ModuleContext
    @ObservationIgnored private var otherSound = OtherSound()
    @ObservationIgnored private var client: NowPlayingClient?
    @ObservationIgnored private var pillState = MusicPill()
    @ObservationIgnored private var artworkData: Data?
    /// The track's position when the drag was let go. A newer one replaces the dragged one.
    @ObservationIgnored private var releasedTimestamp: Date?
    @ObservationIgnored private var isDragging = false
    @ObservationIgnored private var isVolumeHeld = false
    @ObservationIgnored private var isDecoding = false
    /// The track changed under the pointer: what is left of that drag must not seek the new one.
    @ObservationIgnored private var isDragStale = false
    @ObservationIgnored private let artworkDeadline = DeadlineTask()
    @ObservationIgnored private let pillDeadline = DeadlineTask()
    @ObservationIgnored private let scrubDeadline = DeadlineTask()
    /// Set for snapshots. Otherwise the progress follows the time.
    @ObservationIgnored private(set) var fixedDate: Date?

    var l10n: L10n { context.l10n }

    init(context: ModuleContext) {
        self.context = context
        radio = RadioController(settings: context.settings)
    }

    /// While the radio is on it stands where the music's card and pill would.
    var homeCard: AnyView? {
        if radio.state.isOn { return AnyView(RadioCard(music: self)) }
        return hasCard ? AnyView(MusicCard(music: self)) : nil
    }

    /// The one way to stop the radio while its tab, and with it its card, is hidden.
    var menuItem: ModuleMenuItem? {
        guard radio.state.isOn else { return nil }
        return ModuleMenuItem(title: l10n("radio.stop", table: "Music")) { [weak self] in self?.stopRadio() }
    }

    var pill: ModulePill? {
        if radio.state.isOn, let turnedOn = radio.state.turnedOnAt {
            return ModulePill(
                kind: .music, activatedAt: turnedOn,
                leading: AnyView(RadioPillSymbol(music: self)), trailing: AnyView(RadioPillBars(music: self)))
        }
        guard let pillActivatedAt else { return nil }
        return ModulePill(
            kind: .music, activatedAt: pillActivatedAt,
            leading: AnyView(MusicPillArtwork(music: self)), trailing: AnyView(MusicPillBars(music: self)))
    }

    func makeTabView() -> AnyView {
        AnyView(MusicTabView(music: self))
    }

    func start() {
        let client = NowPlayingClient(commands: NowPlayingClient.bundledCommands()) { [weak self] in
            self?.apply($0)
        }
        self.client = client
        client.start()
        radio.statusChanged = { [weak self] in self?.announce($0) }
        radio.start()
    }

    func stop() {
        radio.shutDown()
        client?.stop()
        client = nil
        artworkDeadline.cancel()
        pillDeadline.cancel()
        cancelScrub()
    }

    func tabVisibilityChanged(_ visible: Bool) {
        // A drag that the surface closed on never reports its end.
        if !visible {
            isDragStale = false
            cancelScrub()
            holdVolume(false)
        }
    }

    // MARK: Controls

    func togglePlayPause() {
        // Asked for here, so not to be taken for a late report of the pause the radio sent.
        if radio.state.isOn && !(track?.isPlaying ?? false) { stopRadio() }
        client?.send(.togglePlayPause)
    }
    func next() { client?.send(.next) }
    func previous() { client?.send(.previous) }
    func retry() { client?.retry() }
    func openTab() { show(.music) }
    func openRadio() { show(.radio) }

    private func show(_ page: Page) {
        self.page = page
        context.openTab(.music)
    }

    /// Pauses what the Mac is playing, only when something is, and starts the radio.
    func playRadio() {
        if otherSound.radioStarted(at: Date()) { client?.send(.pause) }
        radio.send(.play)
    }

    func stopRadio() { radio.send(.stop) }

    /// While the pointer holds the volume, the surface must not close under it.
    func holdVolume(_ held: Bool) {
        isVolumeHeld = held
        updatePin()
    }

    private func updatePin() {
        context.setPinned(isDragging || isVolumeHeld)
    }

    private func announce(_ status: RadioState.Status) {
        NSAccessibility.post(
            element: NSApplication.shared, notification: .announcementRequested,
            userInfo: [
                .announcement: l10n.joined([l10n("page.radio", table: "Music"), l10n(status.textKey, table: "Music")]),
                .priority: NSAccessibilityPriorityLevel.medium.rawValue,
            ])
    }

    /// The position to show at `date`.
    func position(at date: Date) -> TimeInterval {
        scrubPosition ?? track?.elapsed(at: date) ?? 0
    }

    /// While the pointer holds the bar, the surface must not close under it.
    func scrub(to position: TimeInterval) {
        guard !isDragStale, let track, track.canSeek else { return }
        scrubDeadline.cancel()
        releasedTimestamp = nil
        isDragging = true
        scrubPosition = min(max(position, 0), track.duration ?? 0)
        updatePin()
    }

    func endScrub() {
        isDragStale = false
        guard isDragging, let position = scrubPosition else { return }
        isDragging = false
        updatePin()
        hold(position)
    }

    /// A drag that ended without being let go seeks nowhere. After `endScrub()` it does nothing.
    func cancelDrag() {
        isDragStale = false
        if isDragging { cancelScrub() }
    }

    /// For VoiceOver, which steps rather than drags.
    func seek(to position: TimeInterval) {
        guard let track, track.canSeek, let duration = track.duration else { return }
        hold(min(max(position, 0), duration))
    }

    /// Seeks, and shows the new position until the stream reports one of its own, or too late.
    private func hold(_ position: TimeInterval) {
        scrubPosition = position
        releasedTimestamp = track?.timestamp
        client?.seek(to: position)
        scrubDeadline.schedule(Date() + 2) { [weak self] in self?.cancelScrub() }
    }

    private func cancelScrub() {
        scrubDeadline.cancel()
        releasedTimestamp = nil
        isDragging = false
        if scrubPosition != nil { scrubPosition = nil }
        updatePin()
    }

    // MARK: Updates

    private func apply(_ update: NowPlayingClient.Update) {
        switch update {
        case .unavailable:
            isUnavailable = true
            apply(track: nil)
        case .playing(let new):
            if isUnavailable { isUnavailable = false }
            apply(track: new)
        }
    }

    private func apply(track reported: NowPlayingState?) {
        // The radio must not show as another app's track, and says nothing about other apps.
        let isOwn = OtherSound.isOwn(reported?.bundleIdentifier, own: Bundle.main.bundleIdentifier)
        let new = isOwn ? nil : reported
        if !isOwn, otherSound.report(isPlaying: new?.isPlaying ?? false, source: new?.bundleIdentifier, at: Date()) {
            radio.send(.otherAudioBegan)
        }
        if scrubPosition != nil {
            let isOtherTrack = new.map { new in !(track?.isSameTrack(as: new) ?? false) } ?? true
            let hasMoved = releasedTimestamp.map { $0 != new?.timestamp } ?? false
            // With no progress bar left there is no drag left either.
            if isOtherTrack && releasedTimestamp == nil { isDragStale = new?.duration != nil }
            if isOtherTrack || hasMoved { cancelScrub() }
        }
        if new?.bundleIdentifier != track?.bundleIdentifier {
            source = new?.bundleIdentifier.flatMap(Self.source)
        }
        if new != track { track = new }
        if hasCard != (new != nil) { hasCard = new != nil }
        refreshArtwork()
        refreshPill()
    }

    private func refreshArtwork() {
        let now = Date()
        let data = track?.artwork(at: now)
        let deadline = track?.artworkDeadline.flatMap { $0 > now ? $0 : nil }
        artworkDeadline.schedule(deadline) { [weak self] in self?.refreshArtwork() }

        if data != artworkData {
            artworkData = data
            // Never the last track's picture under this track's name.
            if artwork != nil { artwork = nil }
            isDecoding = data != nil
            if let data { decode(data) }
        }
        // Also while decoding, or the note would flash before every picture.
        let isAwaiting = isDecoding || (track?.isAwaitingArtwork(at: now) ?? false)
        if isAwaiting != isAwaitingArtwork { isAwaitingArtwork = isAwaiting }
    }

    private func decode(_ data: Data) {
        Task { [weak self] in
            let image = await ArtworkImage.decode(data, filling: MusicArtwork.pixels)
            guard let self, artworkData == data else { return }
            artwork = image
            isDecoding = false
            refreshArtwork()
        }
    }

    private func refreshPill() {
        if let track {
            pillState.update(isPlaying: track.isPlaying, source: track.bundleIdentifier ?? "", now: Date())
        } else {
            pillState.clear()
        }
        if pillState.activatedAt != pillActivatedAt { pillActivatedAt = pillState.activatedAt }
        pillDeadline.schedule(pillState.deadline) { [weak self] in self?.refreshPill() }
    }

    private static func source(of bundleIdentifier: String) -> Source? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }
        let path = url.path(percentEncoded: false)
        var name = FileManager.default.displayName(atPath: path)
        if name.hasSuffix(".app") { name.removeLast(4) }
        return Source(name: name, icon: NSWorkspace.shared.icon(forFile: path))
    }
}

#if DEBUG
extension MusicModule {
    /// A module that shows fixed data and never starts a process.
    static func fixture(
        context: ModuleContext, track: NowPlayingState?, artwork: CGImage? = nil, source: Source? = nil,
        isUnavailable: Bool = false, isAwaitingArtwork: Bool = false, page: Page = .music,
        radio events: [RadioState.Event] = [], date: Date
    ) -> MusicModule {
        let module = MusicModule(context: context)
        module.fixedDate = date
        module.track = track
        module.hasCard = track != nil
        module.artwork = artwork
        module.source = source
        module.isUnavailable = isUnavailable
        module.isAwaitingArtwork = isAwaitingArtwork
        module.pillActivatedAt = track == nil ? nil : date
        module.page = page
        module.radio.rehearse(events, at: date)
        return module
    }
}
#endif
