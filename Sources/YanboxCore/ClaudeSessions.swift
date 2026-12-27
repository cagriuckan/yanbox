import Foundation

public struct ClaudeSession: Equatable, Sendable, Identifiable {
    public enum State: Int, Sendable { case question, failed, working, waiting, cancelled, unknown, idle }
    public let id: String
    public let tool: String
    public let title: String
    public let state: State
    public let lastActivity: Date

    public init(id: String, title: String?, state: State, lastActivity: Date, tool: String = "Claude Code") {
        self.tool = tool
        self.id = id
        let name = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.title = name.isEmpty ? "#" + id.suffix(6) : String(name.prefix(120))
        self.state = state
        self.lastActivity = lastActivity
    }
}

/// Reads Claude Code's local session logs. Never use a message body as a title.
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
            if Task.isCancelled { return [] }
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for url in items where url.pathExtension == "jsonl" {
                guard let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                      now.timeIntervalSince(date) < recentWindow else { continue }
                files.append((url, date))
            }
        }
        // Read each file once. A lazy chain reads them again and crashes if the task is cancelled in between.
        var sessions: [ClaudeSession] = []
        for file in files.sorted(by: { $0.date > $1.date }) {
            if sessions.count == limit || Task.isCancelled { break }
            if let session = session(at: file.url, modified: file.date, now: now) { sessions.append(session) }
        }
        return sessions
    }

    static func session(at url: URL, modified: Date, now: Date) -> ClaudeSession? {
        guard !Task.isCancelled, let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        guard let size = try? h.seekToEnd() else { return nil }
        try? h.seek(toOffset: size > tailBytes ? size - tailBytes : 0)
        guard let data = try? h.readToEnd() else { return nil }
        return parse(tail: data, id: url.deletingPathExtension().lastPathComponent, modified: modified, now: now)
    }

    static func parse(tail: Data, id: String, modified: Date, now: Date) -> ClaudeSession? {
        var title: String?
        let clock = ISO8601DateFormatter()
        clock.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let lines = tail.split(separator: 10).reversed()
        for line in lines where (line.range(of: Data("customTitle".utf8)) != nil || line.range(of: Data("aiTitle".utf8)) != nil) {
            guard let item = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { continue }
            if item["type"] as? String == "custom-title" { title = item["customTitle"] as? String; break }
            if item["type"] as? String == "ai-title", title == nil { title = item["aiTitle"] as? String }
        }
        for line in lines {
            guard let o = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  let type = o["type"] as? String, type == "assistant" || type == "user",
                  o["isSidechain"] as? Bool != true, o["isMeta"] as? Bool != true else { continue }
            let message = o["message"] as? [String: Any]
            let stop = message?["stop_reason"] as? String
            let blocks = message?["content"] as? [[String: Any]] ?? []
            let timestamp = (o["timestamp"] as? String).flatMap { clock.date(from: $0) ?? ISO8601DateFormatter().date(from: $0) } ?? modified
            let age = now.timeIntervalSince(timestamp)
            let state: ClaudeSession.State
            if type == "user", blocks.contains(where: { ($0["text"] as? String)?.hasPrefix("[Request interrupted by user") == true }) {
                state = .cancelled
            } else if type == "assistant", o["isApiErrorMessage"] as? Bool == true {
                state = .failed
            } else if type == "assistant", stop == "tool_use",
                      blocks.contains(where: { $0["type"] as? String == "tool_use" && $0["name"] as? String == "AskUserQuestion" }) {
                state = .question
            } else if type == "assistant", stop == "end_turn" || stop == "stop_sequence" {
                state = age < 3600 ? .waiting : .idle
            } else {
                state = age < workingWindow ? .working : .unknown
            }
            return ClaudeSession(id: id, title: title, state: state, lastActivity: timestamp)
        }
        return nil
    }
}
