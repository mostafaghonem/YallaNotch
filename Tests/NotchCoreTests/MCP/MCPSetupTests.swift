import Foundation
import Testing
import NotchCore

struct MCPSetupTests {
    @Test func givesClientsOnlyTheHeadlessCommand() throws {
        let path = "/Applications/YallaNotch.app/Contents/MacOS/YallaNotch"
        let s = try MCPSetup(executable: URL(fileURLWithPath: path))
        #expect(s.claudeCode == "claude mcp add --transport stdio --scope user yallanotch -- '\(path)' --mcp")
        let root = try JSONSerialization.jsonObject(with: Data(s.desktopJSON.utf8)) as? [String: Any]
        let servers = root?["mcpServers"] as? [String: [String: Any]]
        #expect(servers?["yallanotch"]?["command"] as? String == path)
        #expect(servers?["yallanotch"]?["args"] as? [String] == ["--mcp"])
    }

    @Test func quotesPathsLiterally() throws {
        let path = "/Apps/مجلد $HOME/It's here/YallaNotch"
        let s = try MCPSetup(executable: URL(fileURLWithPath: path))
        #expect(s.claudeCode == #"claude mcp add --transport stdio --scope user yallanotch -- '/Apps/مجلد $HOME/It'\''s here/YallaNotch' --mcp"#)
        let root = try JSONSerialization.jsonObject(with: Data(s.desktopJSON.utf8)) as? [String: Any]
        let servers = root?["mcpServers"] as? [String: [String: Any]]
        #expect(servers?["yallanotch"]?["command"] as? String == path)
        #expect(servers?["yallanotch"]?["args"] as? [String] == ["--mcp"])
    }

    @Test func rejectsInvalidExecutables() throws {
        for url in [
            try #require(URL(string: "https://example.com/YallaNotch")),
            try #require(URL(string: "file://remote.example/Apps/YallaNotch")),
            URL(fileURLWithPath: "/"),
            URL(fileURLWithPath: "/Apps/"),
            URL(fileURLWithPath: "/Apps/line\nbreak"),
            URL(fileURLWithPath: "/Apps/line\rbreak"),
            try #require(URL(string: "file:///Apps/bad%00path")),
        ] {
            #expect(throws: (any Error).self) { try MCPSetup(executable: url) }
        }
    }
}
