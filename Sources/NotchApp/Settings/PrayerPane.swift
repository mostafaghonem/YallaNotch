import AppKit
import NotchCore
import SwiftUI
import UniformTypeIdentifiers

struct PrayerPane: View {
    @Bindable var settings: AppSettings
    let l10n: L10n
    /// Whether the user's sound file can be played.
    let canPlay: @Sendable (Data) async -> Bool
    /// The file is looked for again when the window comes back.
    let timesBecameKey: Int
    @State private var isFileMissing = false

    var body: some View {
        Form {
            Section {
                Picker(text("prayer.city"), selection: city) {
                    ForEach(groups, id: \.group) { group, cities in
                        Section(text("prayer.group.\(group.rawValue)")) {
                            ForEach(cities) { city in
                                Text(name(city)).tag(city.id)
                            }
                        }
                    }
                }
                Picker(text("prayer.method"), selection: $settings.prayerMethod) {
                    ForEach(PrayerMethod.allCases, id: \.self) { method in
                        Text(text("prayer.method.\(method.rawValue)")).tag(method)
                    }
                }
                Picker(text("prayer.asr"), selection: $settings.asrRule) {
                    ForEach(AsrRule.allCases, id: \.self) { rule in
                        Text(text("prayer.asr.\(rule.rawValue)")).tag(rule)
                    }
                }
            } footer: {
                footnote("prayer.mosque")
            }
            Section {
                Picker(text("prayer.pill"), selection: $settings.prayerPill) {
                    ForEach(PrayerPillSetting.allCases, id: \.self) { choice in
                        Text(text("prayer.pill.\(choice.rawValue)")).tag(choice)
                    }
                }
            }
            Section {
                Picker(text("prayer.sound"), selection: soundChoice) {
                    Text(text("prayer.sound.default")).tag(SoundChoice.standard)
                    Text(text("prayer.sound.none")).tag(SoundChoice.silent)
                    if case .file(_, let name) = settings.prayerSound {
                        // A name in another direction than the app's keeps its own order.
                        Text(verbatim: "\u{2068}\(name)\u{2069}").tag(SoundChoice.file)
                    }
                }
                if isFileMissing {
                    Label {
                        Text(text("prayer.sound.missing")).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .font(.callout)
                }
                Button(text("prayer.sound.choose")) { chooseFile() }
            } footer: {
                footnote("prayer.sound.detail")
            }
        }
        .task(id: FileCheck(sound: settings.prayerSound, timesBecameKey: timesBecameKey)) {
            guard case .file(let bookmark, _) = settings.prayerSound else {
                isFileMissing = false
                return
            }
            isFileMissing = !(await canPlay(bookmark))
        }
    }

    private struct FileCheck: Equatable {
        let sound: PrayerSound
        let timesBecameKey: Int
    }

    private enum SoundChoice {
        case standard, silent, file
    }

    private var soundChoice: Binding<SoundChoice> {
        Binding {
            switch settings.prayerSound {
            case .standard: .standard
            case .silent: .silent
            case .file: .file
            }
        } set: { choice in
            switch choice {
            case .standard: settings.prayerSound = .standard
            case .silent: settings.prayerSound = .silent
            // Only listed while it is the choice already.
            case .file: break
            }
        }
    }

    private var city: Binding<String> {
        Binding(
            get: { settings.prayerCity.id },
            set: { settings.prayerCity = PrayerCity.city(id: $0) ?? .cairo })
    }

    private var groups: [(group: PrayerCityGroup, cities: [PrayerCity])] {
        PrayerCityGroup.grouped(PrayerCity.all, locale: l10n.locale, name: name)
    }

    private func name(_ city: PrayerCity) -> String {
        l10n("city.\(city.id)", table: "Cities")
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        Task {
            guard await panel.begin() == .OK, let url = panel.url, let bookmark = try? url.bookmarkData()
            else { return }
            settings.prayerSound = .file(bookmark: bookmark, name: url.lastPathComponent)
        }
    }

    private func footnote(_ key: String) -> some View {
        Text(text(key))
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func text(_ key: String) -> String {
        l10n(key, table: "Settings")
    }
}
