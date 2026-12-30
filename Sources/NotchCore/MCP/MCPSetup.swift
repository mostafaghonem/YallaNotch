import Foundation

public struct MCPSetup {
    public let claudeCode: String
    public let desktopJSON: String

    public init(executable: URL) throws {
        let path = executable.path(percentEncoded: false)
        let host = executable.host(percentEncoded: false) ?? ""
        guard executable.isFileURL, host.isEmpty || host.lowercased() == "localhost",
              !executable.hasDirectoryPath,
              path.hasPrefix("/"), !path.hasSuffix("/"),
              !path.unicodeScalars.contains(where: { $0.value == 0 || CharacterSet.newlines.contains($0) })
        else { throw CocoaError(.fileReadInvalidFileName) }

        let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
        claudeCode = "claude mcp add --transport stdio --scope user yallanotch -- '\(escaped)' --mcp"

        let server: [String: Any] = ["command": path, "args": ["--mcp"]]
        let data = try JSONSerialization.data(
            withJSONObject: ["mcpServers": ["yallanotch": server]],
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        desktopJSON = String(decoding: data, as: UTF8.self)
    }
}
