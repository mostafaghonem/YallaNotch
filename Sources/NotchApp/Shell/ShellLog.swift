#if DEBUG
import Foundation
import os

/// Debug builds only. Never log what a drag carries.
let shellLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "shell")
#endif
