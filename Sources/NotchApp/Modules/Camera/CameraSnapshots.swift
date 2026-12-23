#if DEBUG
import NotchCore
import SwiftUI

extension CameraModule {
    /// The module on a camera that is all fixture, never asked for.
    static func fixture(context: ModuleContext) -> CameraModule {
        CameraModule(context: context, source: FixtureCamera(), defaults: ForgetfulPick(), openURL: { _ in })
    }
}

extension CameraModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        let builtIn = CameraDevice(
            id: "built-in", name: SnapshotScene.text("MacBook Pro Camera", "كاميرا MacBook Pro", context),
            isBuiltIn: true, isContinuity: false)
        let phone = CameraDevice(
            id: "phone",
            name: SnapshotScene.text(
                "Alexandra’s iPhone 17 Pro Max Camera", "كاميرا iPhone 17 Pro Max الخاص بعبد الرحمن", context),
            isBuiltIn: false, isContinuity: true)
        let closed = CameraDevice(
            id: "built-in", name: builtIn.name, isBuiltIn: true, isContinuity: false, isSuspended: true)

        /// The tab with a camera that is all fixture: nothing here touches the hardware.
        func tab(
            _ source: FixtureCamera, then: (CameraModule, FixtureCamera) -> Void = { _, _ in }
        ) -> AnyView {
            let module = CameraModule(
                context: context, source: source, defaults: ForgetfulPick(), openURL: { _ in })
            module.tabVisibilityChanged(true)
            then(module, source)
            let home = HomeModule(context: context, features: [], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, module], tab: .camera)
        }

        return [
            ("camera-not-asked", tab(FixtureCamera(permission: .notDetermined))),
            ("camera-denied", tab(FixtureCamera(permission: .denied))),
            ("camera-restricted", tab(FixtureCamera(permission: .restricted))),
            ("camera-none", tab(FixtureCamera(devices: []))),
            ("camera-starting", tab(FixtureCamera(devices: [builtIn], starts: false))),
            ("camera-starting-picker", tab(FixtureCamera(devices: [builtIn, phone], starts: false))),
            ("camera-running", tab(FixtureCamera(devices: [builtIn]))),
            ("camera-running-picker", tab(FixtureCamera(devices: [builtIn, phone]))),
            ("camera-running-long-name", tab(FixtureCamera(devices: [builtIn, phone])) { module, _ in
                module.pick(phone.id)
            }),
            ("camera-choose", tab(FixtureCamera(devices: [phone]))),
            ("camera-suspended", tab(FixtureCamera(devices: [closed, phone]))),
            ("camera-disconnected", tab(FixtureCamera(devices: [builtIn])) { _, source in
                source.changed?([])
            }),
            ("camera-interrupted", tab(FixtureCamera(devices: [builtIn, phone])) { _, source in
                source.report?(.interrupted(ticket: source.ticket))
            }),
            ("camera-failed", tab(FixtureCamera(devices: [builtIn])) { _, source in
                source.report?(.failed(ticket: source.ticket))
            }),
        ]
    }
}

/// Answers at once, and draws a stand-in where the picture would be.
private final class FixtureCamera: CameraSource {
    let permission: CameraPermission
    private let devices: [CameraDevice]
    private let starts: Bool
    private(set) var ticket = 0
    private(set) var changed: (([CameraDevice]) -> Void)?
    var report: ((CameraSwitch.Event) -> Void)?

    init(permission: CameraPermission = .authorized, devices: [CameraDevice] = [], starts: Bool = true) {
        self.permission = permission
        self.devices = devices
        self.starts = starts
    }

    func requestAccess() async {}

    func watchDevices(_ changed: @escaping ([CameraDevice]) -> Void) {
        self.changed = changed
        changed(devices)
    }

    func stopWatching() { changed = nil }

    func start(deviceID: String, ticket: Int) {
        self.ticket = ticket
        if starts { report?(.started(ticket: ticket)) }
    }

    func stop() {}
    func shutDown() {}

    func makePreview(cornerRadius: CGFloat) -> AnyView {
        AnyView(StandInPicture().clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)))
    }
}

/// Someone at a desk, framed as a 16:9 camera frames them, then cut as the preview cuts: filling
/// the frame, never stretched. A picture does not follow the language's direction.
private struct StandInPicture: View {
    /// A picture looks the same in every theme.
    private let theme = Theme(.black)

    var body: some View {
        GeometryReader { area in
            let scale = max(area.size.width / 160, area.size.height / 90)
            Canvas { context, _ in
                context.translateBy(x: (area.size.width - 160 * scale) / 2, y: (area.size.height - 90 * scale) / 2)
                context.scaleBy(x: scale, y: scale)
                let wall = Path(CGRect(x: 0, y: 0, width: 160, height: 90))
                context.fill(wall, with: .color(theme.surface))
                context.fill(wall, with: .color(theme.textSecondary.opacity(0.4)))
                // A shelf on one side, so that a flipped picture shows.
                context.fill(Path(CGRect(x: 8, y: 22, width: 34, height: 3)), with: .color(theme.textSecondary))
                context.fill(Path(CGRect(x: 12, y: 12, width: 6, height: 10)), with: .color(theme.textSecondary))
                let neck = Path(CGRect(x: 72, y: 50, width: 16, height: 22))
                context.fill(neck, with: .color(theme.textSecondary))
                let shoulders = Path(roundedRect: CGRect(x: 44, y: 68, width: 72, height: 48), cornerRadius: 24)
                context.fill(shoulders, with: .color(theme.card))
                let head = Path(ellipseIn: CGRect(x: 62, y: 18, width: 36, height: 44))
                context.fill(head, with: .color(theme.textPrimary))
                var hair = Path()
                hair.move(to: CGPoint(x: 61, y: 40))
                hair.addCurve(
                    to: CGPoint(x: 99, y: 38), control1: CGPoint(x: 52, y: 6), control2: CGPoint(x: 104, y: 8))
                hair.addCurve(
                    to: CGPoint(x: 61, y: 40), control1: CGPoint(x: 92, y: 20), control2: CGPoint(x: 70, y: 34))
                context.fill(hair, with: .color(theme.surface))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Reads nothing and keeps nothing. `Sendable` is safe, as it has no state.
private nonisolated final class ForgetfulPick: UserDefaults, @unchecked Sendable {
    override func string(forKey defaultName: String) -> String? { nil }
    override func set(_ value: Any?, forKey defaultName: String) {}
}
#endif
