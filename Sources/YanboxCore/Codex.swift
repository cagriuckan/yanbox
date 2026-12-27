import Foundation

public struct Quota: Identifiable, Sendable {
    public let minutes: Int
    public let remaining: Double
    public let reset: Date?
    /// The window has started over since this reading, so what remains is unknown.
    public let expired: Bool
    public var id: Int { minutes }
    public init(minutes: Int, remaining: Double, reset: Date?, expired: Bool = false) {
        self.expired = expired
        self.minutes = minutes
        self.remaining = remaining
        self.reset = reset
    }
}

public struct CodexReading: Sendable {
    public var sessions: [ClaudeSession] = []
    public var quotas: [Quota] = []
    public var measured: Date?
    public init() {}

    // Only inspect recent rollouts. Read metadata separately because the tail may start mid-turn.
    public static func recent(now: Date = Date(), chats: Bool = true, limits: Bool = true) -> Self {
        guard chats || limits else { return Self() }
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions")
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy/MM/dd"
        var files: [(URL, Date)] = []
        var names: [URL: String] = [:]
        if let entries = ChatIndex.recent(root: root, now: now, names: chats) {
            for entry in entries {
                guard let date = try? entry.file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { continue }
                files.append((entry.file, date))
                names[entry.file] = entry.name
            }
        } else {
            for offset in 0...2 {
                let dir = root.appendingPathComponent(fmt.string(from: now.addingTimeInterval(-86400 * Double(offset))))
                let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])
                for url in urls ?? [] where url.pathExtension == "jsonl" {
                    if let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                       now.timeIntervalSince(date) < 43200 { files.append((url, date)) }
                }
            }
        }
        var result = Self()
        for (url, date) in files.sorted(by: { $0.1 > $1.1 }).prefix(8) {
            if Task.isCancelled { break }
            guard let file = try? FileHandle(forReadingFrom: url) else { continue }
            defer { try? file.close() }
            var head = Data()
            if chats {
                guard let line = try? file.read(upToCount: 262144)?.split(separator: 10).first else { continue }
                head = Data(line)
            }
            guard let size = try? file.seekToEnd() else { continue }
            try? file.seek(toOffset: size > 524288 ? size - 524288 : 0)
            guard let tail = try? file.readToEnd() else { continue }
            result.add(head: head, tail: tail, id: url.deletingPathExtension().lastPathComponent, date: date, now: now, title: names[url], chats: chats, limits: limits)
        }
        return result
    }

    mutating func add(head: Data, tail: Data, id: String, date: Date, now: Date, title: String? = nil, chats: Bool = true, limits: Bool = true) {
        typealias Object = [String: Any]
        if chats {
            guard let meta = try? JSONSerialization.jsonObject(with: head) as? Object,
                  let info = meta["payload"] as? Object, (info["source"] as? Object)?["subagent"] == nil else { return }
        }
        let clock = ISO8601DateFormatter()
        clock.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var state: ClaudeSession.State?
        var changed = date
        var foundLimit = false
        let marker = Data("token_count".utf8)
        for line in tail.split(separator: 10).reversed() {
            if Task.isCancelled { return }
            if (!chats || state != nil) && line.range(of: marker) == nil { continue }
            guard let event = try? JSONSerialization.jsonObject(with: Data(line)) as? Object,
                  let kind = event["type"] as? String, ["event_msg", "response_item"].contains(kind), let p = event["payload"] as? Object,
                  let type = p["type"] as? String else { continue }
            if chats && state == nil {
                switch type {
                case "task_complete":
                    state = (p["last_agent_message"] as? String)?.isEmpty == false ? .waiting : .idle
                case "turn_aborted": state = .cancelled
                case "turn_failed": state = .failed
                case "function_call":
                    let name = p["name"] as? String
                    state = name == "request_user_input" ? .question : .working
                case "custom_tool_call", "custom_tool_call_output", "function_call_output", "reasoning": state = .working
                case "task_started", "user_message", "agent_message", "exec_command_begin": state = .working
                default: break
                }
                if state != nil, let stamp = event["timestamp"] as? String {
                    changed = clock.date(from: stamp) ?? ISO8601DateFormatter().date(from: stamp) ?? date
                }
            }
            if limits, !foundLimit, type == "token_count", let limits = p["rate_limits"] as? Object,
               (limits["limit_id"] as? String ?? "codex") == "codex",
               let stamp = event["timestamp"] as? String,
               let at = clock.date(from: stamp) ?? ISO8601DateFormatter().date(from: stamp) {
                foundLimit = true
                if at > (measured ?? .distantPast) {
                    measured = at
                    quotas = ["primary", "secondary"].compactMap { key in
                        guard let window = limits[key] as? Object, let minutes = window["window_minutes"] as? Int,
                              minutes > 0, let used = window["used_percent"] as? Double, (0...100).contains(used),
                              let epoch = window["resets_at"] as? Double, epoch > now.timeIntervalSince1970 else { return nil }
                        return Quota(minutes: minutes, remaining: 1 - used / 100, reset: Date(timeIntervalSince1970: epoch))
                    }
                }
            }
            if (!limits || foundLimit) && (!chats || state != nil) { break }
        }
        guard chats else { return }
        let age = now.timeIntervalSince(changed)
        var status = state ?? .unknown
        if status == .working && age > 600 { status = .unknown }
        if status == .waiting && age > 3600 { status = .idle }
        sessions.append(ClaudeSession(id: "codex-" + id, title: title,
                                      state: status, lastActivity: changed, tool: "Codex"))
    }
}
