import Foundation
import Testing

@testable import NotchCore

/// Holds the real assertion for a moment, under a name of its own. It changes no setting.
@MainActor
struct SleepAssertionTests {
    private let name = "YallaNotch test \(UUID().uuidString)"

    /// The lines of `pmset -g assertions` with this test's name.
    private func listed() throws -> [Substring] {
        let pmset = Process()
        pmset.executableURL = URL(filePath: "/usr/bin/pmset")
        pmset.arguments = ["-g", "assertions"]
        let pipe = Pipe()
        pmset.standardOutput = pipe
        try pmset.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        pmset.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: "\n").filter { $0.contains(name) }
    }

    @Test func isListedWhileHeldAndThenGone() throws {
        let assertion = SleepAssertion(name: name)
        defer { assertion.release() }
        #expect(assertion.hold())
        #expect(assertion.hold())
        let held = try listed()
        #expect(held.count == 1)
        #expect(held.first?.contains("PreventUserIdleDisplaySleep") == true)
        print("pmset while held: \(held.first ?? "")")
        assertion.release()
        #expect(try listed().isEmpty)
    }
}
