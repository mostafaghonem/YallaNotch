import NotchCore
import SwiftUI

/// The picture sits in the middle, right under the camera, so that looking at it is looking close
/// to the lens. The camera picker, when there is one, is beside it.
struct CameraTabView: View {
    let module: CameraModule
    @Environment(\.theme) private var theme

    private static let pictureSize = CGSize(width: 288, height: Theme.Metrics.contentSize.height)
    private static let pickerWidth =
        (Theme.Metrics.contentSize.width - pictureSize.width) / 2 - Theme.Metrics.contentInset
        - Theme.Metrics.cardSpacing

    var body: some View {
        let camera = module.camera
        ZStack {
            content(camera.state)
            if camera.showsPicker {
                picker(camera)
                    .frame(width: Self.pickerWidth)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, Theme.Metrics.contentInset)
            }
        }
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    @ViewBuilder
    private func content(_ state: CameraState) -> some View {
        switch state {
        case .needsAccess:
            explanation("access.message") {
                action("access.allow") { module.allowAccess() }
                    .disabled(module.isRequestingAccess)
            }
        case .denied:
            explanation("denied.message") { settingsButton }
        case .restricted:
            explanation("restricted.message") { settingsButton }
        case .noCamera:
            explanation("none.message") { EmptyView() }
        case .off:
            placeholder("mirror.off")
        case .looking, .starting:
            placeholder("mirror.starting")
        case .running:
            slot { module.preview(cornerRadius: theme.cardRadius) }
                .modifier(Mirror(label: text("mirror.label"), value: text("mirror.on")))
        case .chooseCamera:
            slot { sentence("choose.message") }
        case .suspended:
            slot { sentence("suspended.message") }
        case .lost(let trouble):
            slot {
                VStack(spacing: Theme.Metrics.cardSpacing) {
                    sentence(Self.key(trouble))
                    action("retry") { module.retry() }
                }
            }
        }
    }

    private static func key(_ trouble: CameraTrouble) -> String {
        switch trouble {
        case .disconnected: "lost.disconnected"
        case .interrupted: "lost.interrupted"
        case .failed: "lost.failed"
        }
    }

    /// The calm stand-in for a picture that is not there, at the picture's size.
    private func placeholder(_ valueKey: String) -> some View {
        slot {
            Image(systemName: "web.camera")
                .font(Theme.Fonts.number)
                .foregroundStyle(theme.textSecondary)
        }
        .modifier(Mirror(label: text("mirror.label"), value: text(valueKey)))
    }

    /// Where the picture is, or would be.
    private func slot(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .frame(width: Self.pictureSize.width, height: Self.pictureSize.height)
            .background(theme.card, in: RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
    }

    /// For a state with no picture to come until the user does something.
    private func explanation(_ key: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: 12) {
            sentence(key)
            action()
        }
        .frame(maxWidth: 420)
    }

    private func sentence(_ key: String) -> some View {
        Text(text(key))
            .font(Theme.Fonts.body)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.Metrics.cardPadding)
    }

    private var settingsButton: some View {
        action("settings.open") { module.openPrivacySettings() }
    }

    private func action(_ key: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(text(key))
                .font(Theme.Fonts.emphasis)
                .padding(.horizontal, 14)
                .frame(height: 28)
        }
        .buttonStyle(.notch(.prominent))
    }

    private func picker(_ camera: CameraSwitch) -> some View {
        let name = camera.selected?.name ?? text("picker.choose")
        let selection = Binding(get: { camera.selected?.id ?? "" }, set: { module.pick($0) })
        return Menu {
            Picker(text("picker.label"), selection: selection) {
                ForEach(camera.devices ?? []) { device in
                    Text(verbatim: device.name).tag(device.id)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 4) {
                Text(verbatim: name)
                    .font(Theme.Fonts.detailEmphasis)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Image(systemName: "chevron.up.chevron.down")
                    .font(Theme.Fonts.detail)
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 28)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.notch(.selected))
        .help(name)
        .accessibilityLabel(text("picker.label"))
        .accessibilityValue(name)
    }

    private func text(_ key: String) -> String {
        module.l10n(key, table: "Camera")
    }
}

/// What VoiceOver is told about the picture, or the place held for it.
private struct Mirror: ViewModifier {
    let label: String
    let value: String

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel(label)
            .accessibilityValue(value)
    }
}
