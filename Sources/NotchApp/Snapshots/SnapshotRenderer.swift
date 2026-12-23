#if DEBUG
import AppKit
import NotchCore
import SwiftUI

/// `--snapshots <dir>`: writes every scene in each theme and language as a PNG, and one contact
/// sheet per provider and language. The views are hosted in a window that is never shown.
enum SnapshotRenderer {
    private static let providers: [any SnapshotProviding.Type] = [
        ShellSnapshots.self, OpenAlertSnapshots.self, AccessibilitySnapshots.self, HomeModule.self, MusicModule.self, TimerModule.self, CalendarModule.self,
        TasksModule.self, PrayerModule.self,
        TrayModule.self, ClipboardModule.self, NotesModule.self, CameraModule.self, BatteryModule.self, SessionsModule.self, LinksModule.self,
        QuickSettingsModule.self,
    ]

    private static let languages: [(code: String, choice: LanguageChoice, region: Locale)] = [
        ("en", .english, Locale(identifier: "en_US")),
        ("ar", .arabic, Locale(identifier: "ar_EG")),
    ]

    private struct Shot {
        let name: String
        /// The theme or the window's appearance: one column of the contact sheet.
        let column: String
        /// In points. The pixels stay on disk until the contact sheet draws them.
        let size: CGSize
        let file: URL
    }

    /// Returns the process's exit code.
    static func run(directory: String) -> Int32 {
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        let defaults = BlankDefaults()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var count = 0
            var sheets = 0
            for language in languages {
                // One sheet per provider: a single sheet of everything took hundreds of megabytes.
                for provider in providers {
                    var shots: [Shot] = []
                    for theme in ThemeID.allCases {
                        let settings = AppSettings(defaults: defaults)
                        settings.theme = theme
                        settings.language = language.choice
                        let context = ModuleContext(
                            settings: settings, l10n: L10n(settings: settings, baseLocale: language.region),
                            postAlert: { _ in }, retractAlert: { _ in }, openTab: { _ in }, setPinned: { _ in })
                        for scene in provider.snapshots(context: context) {
                            let file = folder.appending(path: "\(scene.name)-\(theme.rawValue)-\(language.code).png")
                            guard let size = try save(scene.view, to: file) else { return 1 }
                            shots.append(Shot(name: scene.name, column: theme.rawValue, size: size, file: file))
                            count += 1
                        }
                    }
                    let name = "contact-\(language.code)-\(provider).png"
                    guard try writeSheet(shots, to: folder.appending(path: name)) else { return 1 }
                    sheets += 1
                }
                var shots: [Shot] = []
                for appearance in SettingsSnapshots.Appearance.allCases {
                    for scene in SettingsSnapshots.scenes {
                        let file = folder.appending(path: "settings-\(scene.name)-\(appearance)-\(language.code).png")
                        let image = try autoreleasepool {
                            let window = SettingsSnapshots.window(
                                scene, appearance: appearance, language: language.choice, region: language.region)
                            return try capture(window, scrolledTo: scene.scroll, to: file)
                        }
                        guard let image else { return 1 }
                        shots.append(Shot(name: scene.name, column: "\(appearance)", size: image, file: file))
                        count += 1
                    }
                }
                let name = "contact-\(language.code)-Settings.png"
                guard try writeSheet(shots, to: folder.appending(path: name)) else { return 1 }
                sheets += 1
            }
            print("wrote \(count) snapshots and \(sheets) contact sheets to \(folder.path)")
            return 0
        } catch {
            print("snapshots failed: \(error)")
            return 1
        }
    }

    /// Renders one view to `file` and returns its size in points, or nil if it could not be drawn.
    private static func save(_ view: AnyView, to file: URL) throws -> CGSize? {
        // No run loop drains here: without a pool every window lives until exit.
        try autoreleasepool {
            guard let image = render(view) else { return nil }
            try write(image, to: file)
            return image.size
        }
    }

    /// Draws a window that is never shown, title bar included.
    private static func capture(_ window: NSWindow, scrolledTo fraction: Double, to file: URL) throws -> CGSize? {
        guard let frame = window.contentView?.superview else { return nil }
        frame.layoutSubtreeIfNeeded()
        // Longer than a panel needs: forms and tab views settle over a few turns.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        if fraction > 0 {
            guard scroll(in: frame, to: fraction) else { return nil }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        }
        guard let image = bitmap(size: frame.bounds.size, scale: 2) else { return nil }
        frame.cacheDisplay(in: frame.bounds, to: image)
        window.contentView = nil
        try write(image, to: file)
        return image.size
    }

    /// Scrolls the first scroll view found, which in a pane is the form. False if there is none.
    private static func scroll(in view: NSView, to fraction: Double) -> Bool {
        guard let scrollView = view as? NSScrollView, let content = scrollView.documentView else {
            return view.subviews.contains { scroll(in: $0, to: fraction) }
        }
        let clip = scrollView.contentView
        let hidden = max(0, content.frame.height - clip.bounds.height)
        let y = content.isFlipped ? hidden * fraction : hidden * (1 - fraction)
        clip.scroll(to: CGPoint(x: clip.bounds.minX, y: y))
        scrollView.reflectScrolledClipView(clip)
        return true
    }

    private static func writeSheet(_ shots: [Shot], to file: URL) throws -> Bool {
        try autoreleasepool {
            guard let sheet = contactSheet(shots) else { return false }
            try write(sheet, to: file)
            return true
        }
    }

    private static func render(_ view: AnyView) -> NSBitmapImageRep? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let host = NSHostingView(rootView: ZStack(alignment: .top) {
            Wallpaper()
            view
        }
        .fixedSize()
        .environment(\.calendar, calendar)
        .environment(\.timeZone, .gmt)
        .environment(\.standsInForGlass, true))
        let size = host.fittingSize
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless,
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // One turn of the run loop, for what SwiftUI settles after the first layout.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        guard let image = bitmap(size: size, scale: 2) else { return nil }
        host.cacheDisplay(in: host.bounds, to: image)
        window.contentView = nil
        return image
    }

    private static func bitmap(size: CGSize, scale: CGFloat) -> NSBitmapImageRep? {
        let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        image?.size = size
        return image
    }

    private static func write(_ image: NSBitmapImageRep, to url: URL) throws {
        guard let data = image.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url)
    }

    /// Scenes down, themes or appearances across, at actual size, each with its name.
    private static func contactSheet(_ shots: [Shot]) -> NSBitmapImageRep? {
        var names: [String] = []
        for shot in shots where !names.contains(shot.column) { names.append(shot.column) }
        let columns = names.map { name in shots.filter { $0.column == name } }
        let label: CGFloat = 18
        let gap: CGFloat = 8
        let width = columns[0].map(\.size.width).max() ?? 0
        let size = CGSize(
            width: CGFloat(columns.count) * (width + gap) + gap,
            height: columns[0].reduce(gap) { $0 + $1.size.height + label + gap })
        guard let sheet = bitmap(size: size, scale: 1), let context = NSGraphicsContext(bitmapImageRep: sheet)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        for (column, shots) in columns.enumerated() {
            let x = gap + CGFloat(column) * (width + gap)
            var top = size.height - gap
            for shot in shots {
                let name = "\(shot.name) · \(shot.column)"
                name.draw(at: CGPoint(x: x, y: top - label + 3), withAttributes: [
                    .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.black,
                ])
                top -= label + shot.size.height
                let drawn = autoreleasepool {
                    NSImage(contentsOf: shot.file)?.representations.first?
                        .draw(in: NSRect(origin: CGPoint(x: x, y: top), size: shot.size))
                }
                guard drawn == true else { return nil }
                top -= gap
            }
        }
        return sheet
    }
}

/// Reads nothing and keeps nothing: snapshots start from the default settings, whatever the
/// user chose, and leave no preferences behind. `Sendable` is safe, as it has no state.
nonisolated final class BlankDefaults: UserDefaults, @unchecked Sendable {
    override func object(forKey defaultName: String) -> Any? { nil }
    override func string(forKey defaultName: String) -> String? { nil }
    override func stringArray(forKey defaultName: String) -> [String]? { nil }
    override func set(_ value: Any?, forKey defaultName: String) {}
    override func set(_ value: Bool, forKey defaultName: String) {}
}

/// Stands in for a desktop, so that black, white and glass all show.
private struct Wallpaper: View {
    var body: some View {
        ZStack {
            Color(.sRGB, red: 0.36, green: 0.43, blue: 0.52)
            GeometryReader { area in
                Circle()
                    .fill(Color(.sRGB, red: 0.62, green: 0.55, blue: 0.62))
                    .frame(width: area.size.width * 0.5)
                    .position(x: area.size.width * 0.18, y: area.size.height * 0.75)
                Circle()
                    .fill(Color(.sRGB, red: 0.45, green: 0.62, blue: 0.62))
                    .frame(width: area.size.width * 0.4)
                    .position(x: area.size.width * 0.82, y: area.size.height * 0.2)
            }
        }
        .clipped()
    }
}
#endif
