import Foundation

/// One Codable value in one JSON file. A damaged file is set aside and never overwritten, because
/// it may hold data that can still be recovered. Without a URL nothing is written.
public struct SavedFile<Value: Codable & Sendable>: Sendable {
    public enum Trouble: Equatable, Sendable {
        /// The file was damaged. It was kept beside the new one.
        case setAside
        /// The file is there and cannot be read, or set aside, so it is left alone and nothing is saved.
        case unreadable
        /// The last save could not be written.
        case notSaved
    }

    public private(set) var trouble: Trouble?
    private let url: URL?
    private var canSave = true

    public init(url: URL?) {
        self.url = url
    }

    /// Nil when there is no file yet, or it could not be read.
    public mutating func load() -> Value? {
        guard let url else { return nil }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            giveUp()
            return nil
        }
        guard let value = try? JSONDecoder().decode(Value.self, from: data) else {
            if setAside(url) { trouble = .setAside } else { giveUp() }
            return nil
        }
        return value
    }

    public mutating func save(_ value: Value) {
        guard canSave, let url else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
            if trouble == .notSaved { trouble = nil }
        } catch {
            trouble = .notSaved
        }
    }

    /// A damaged file set aside is news once; what stops saving stays said.
    public mutating func forgetSetAside() {
        if trouble == .setAside { trouble = nil }
    }

    private mutating func giveUp() {
        canSave = false
        trouble = .unreadable
    }

    /// Moves a damaged file to a name that is free, so that none set aside before is lost.
    private func setAside(_ file: URL) -> Bool {
        let folder = file.deletingLastPathComponent()
        let name = file.deletingPathExtension().lastPathComponent
        for number in 1...100 {
            let suffix = number == 1 ? "" : "-\(number)"
            let target = folder.appending(path: "\(name).damaged\(suffix).\(file.pathExtension)")
            // Fails when the target is taken.
            if (try? FileManager.default.moveItem(at: file, to: target)) != nil { return true }
        }
        return false
    }
}
