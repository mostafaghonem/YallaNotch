import Foundation
import os

/// Kept in release builds. Never log what an alert says: no message, title, link or file name.
let alertLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "alerts")

#if DEBUG
/// Debug builds only. Never log what a drag carries.
let shellLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "shell")
#endif
