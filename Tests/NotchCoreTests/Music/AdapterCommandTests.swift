import NotchCore
import Testing

private let adapter = AdapterCommands(script: "/an app/adapter.pl", framework: "/an app/A.framework")

struct AdapterCommandTests {
    @Test func theStreamRunsThroughTheShellWithPathsAsArguments() {
        let command = adapter.stream
        #expect(command.executable == "/bin/sh")
        #expect(command.arguments == [
            "-c", ShellWrapper.script, "sh", "/usr/bin/perl", "/an app/adapter.pl", "/an app/A.framework",
            "stream", "--micros",
        ])
        #expect(!ShellWrapper.script.contains("adapter"))
    }

    @Test func sendNamesTheCommandByNumber() {
        let command = adapter.send(.togglePlayPause)
        #expect(command.executable == "/usr/bin/perl")
        #expect(command.arguments == ["/an app/adapter.pl", "/an app/A.framework", "send", "2"])
        #expect(adapter.send(.next).arguments.last == "4")
        #expect(adapter.send(.previous).arguments.last == "5")
    }

    @Test func seekIsInWholeMicrosecondsAndNeverNegative() {
        #expect(adapter.seek(to: 90.5).arguments.suffix(2) == ["seek", "90500000"])
        #expect(adapter.seek(to: -3).arguments.last == "0")
        #expect(adapter.seek(to: .nan).arguments.last == "0")
    }
}
