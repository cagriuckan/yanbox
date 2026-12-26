import Foundation

public struct ClaudeSession: Equatable, Sendable, Identifiable {
    public enum State: Sendable { case working, waiting, idle }
    public let id: String
    public let project: String
    public let state: State
    public let lastActivity: Date

    public init(id: String, project: String, state: State, lastActivity: Date) {
        self.id = id; self.project = project; self.state = state; self.lastActivity = lastActivity
    }
}

/// Reads Claude Code's local session logs. Only the folder name and turn state are kept, never message text.
public enum ClaudeSessions {
    static let tailBytes: UInt64 = 256 * 1024
    static let recentWindow: TimeInterval = 12 * 3600
    /// Long tool runs write nothing, so an unfinished turn counts as working for this long.
    static let workingWindow: TimeInterval = 10 * 60

    public static var defaultRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
    }

    public static func recent(root: URL = defaultRoot, now: Date = Date(), limit: Int = 5) -> [ClaudeSession] {
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        var files: [(url: URL, date: Date)] = []
        for dir in dirs {
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for url in items where url.pathExtension == "jsonl" {
                guard let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                      now.timeIntervalSince(date) < recentWindow else { continue }
                files.append((url, date))
            }
        }
        return files.sorted { $0.date > $1.date }.lazy
            .compactMap { session(at: $0.url, modified: $0.date, now: now) }
            .prefix(limit).map { $0 }
    }

    static func session(at url: URL, modified: Date, now: Date) -> ClaudeSession? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        guard let size = try? h.seekToEnd() else { return nil }
        try? h.seek(toOffset: size > tailBytes ? size - tailBytes : 0)
        guard let data = try? h.readToEnd() else { return nil }
        return parse(tail: data, id: url.deletingPathExtension().lastPathComponent, modified: modified, now: now)
    }

    static func parse(tail: Data, id: String, modified: Date, now: Date) -> ClaudeSession? {
        for line in tail.split(separator: UInt8(ascii: "\n")).reversed() {
            guard let o = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  let type = o["type"] as? String, type == "assistant" || type == "user",
                  o["isSidechain"] as? Bool != true,
                  let cwd = o["cwd"] as? String else { continue }
            let stop = (o["message"] as? [String: Any])?["stop_reason"] as? String
            let finished = type == "assistant" && stop != nil && stop != "tool_use"
            let age = now.timeIntervalSince(modified)
            let state: ClaudeSession.State = finished ? (age < 3600 ? .waiting : .idle) : (age < workingWindow ? .working : .idle)
            return ClaudeSession(id: id, project: (cwd as NSString).lastPathComponent, state: state, lastActivity: modified)
        }
        return nil
    }
}
