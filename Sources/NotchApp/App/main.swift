import AppKit

let application = NSApplication.shared

#if DEBUG
if let flag = CommandLine.arguments.firstIndex(of: "--snapshots"), flag + 1 < CommandLine.arguments.count {
    application.setActivationPolicy(.prohibited)
    exit(SnapshotRenderer.run(directory: CommandLine.arguments[flag + 1]))
}
#endif

let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
