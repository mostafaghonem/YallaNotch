import Foundation
@testable import NotchCore

/// A temporary folder that stands for the user's home, with made-up sessions in it.
struct SessionSandbox {
    let home: URL

    init() throws {
        home = FileManager.default.temporaryDirectory.appending(path: "sessions-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    func remove() { try? FileManager.default.removeItem(at: home) }

    func url(_ path: String) -> URL { home.appending(path: path) }

    @discardableResult
    func write(_ path: String, _ text: String, changed: Date? = nil) throws -> URL {
        let url = url(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        if let changed { try touch(url, changed) }
        return url
    }

    /// Adds to the end of the same file, as the tools do.
    func append(_ path: String, _ text: String, changed: Date? = nil) throws {
        let handle = try FileHandle(forWritingTo: url(path))
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
        if let changed { try touch(url(path), changed) }
    }

    func touch(_ url: URL, _ date: Date) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path(percentEncoded: false))
    }
}

/// Made-up lines in the two tools' formats.
enum Lines {
    static func json(_ object: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self) + "\n"
    }

    static func toolUse(_ name: String, description: String? = nil, sidechain: Bool = false) -> String {
        var input: [String: Any] = ["command": "made up command"]
        if let description { input["description"] = description }
        return json([
            "type": "assistant", "isSidechain": sidechain,
            "message": ["role": "assistant", "content": [["type": "tool_use", "name": name, "input": input]]],
        ])
    }

    static func toolResult() -> String {
        json([
            "type": "user", "toolUseResult": ["ok": true],
            "message": ["role": "user", "content": [["type": "tool_result", "content": "made up"]]],
        ])
    }

    static func prompt(_ text: String = "made up prompt", meta: Bool = false, sidechain: Bool = false) -> String {
        json([
            "type": "user", "isMeta": meta, "isSidechain": sidechain,
            "message": ["role": "user", "content": text],
        ])
    }

    static func event(_ type: String) -> String {
        json(["type": "event_msg", "payload": ["type": type]])
    }

    static func codexCall(_ name: String, type: String = "function_call", input: String? = nil) -> String {
        var payload: [String: Any] = ["type": type, "name": name]
        if let input { payload["input"] = input }
        return json(["type": "response_item", "payload": payload])
    }

    static func codexMeta(id: String, cwd: String = "/made/up/project", thread: String = "user") -> String {
        json([
            "type": "session_meta",
            "payload": ["id": id, "cwd": cwd, "thread_source": thread, "originator": "made up"],
        ])
    }

    static func codexIndex(_ id: String, _ name: String) -> String {
        json(["id": id, "thread_name": name, "updated_at": "2026-12-22T10:00:00Z"])
    }
}

extension Data {
    static func lines(_ text: String) -> [Data] {
        text.split(separator: "\n").map { Data($0.utf8) }
    }
}
