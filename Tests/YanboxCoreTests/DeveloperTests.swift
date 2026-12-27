import XCTest
@testable import YanboxCore

final class DeveloperTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1700000000)
    private let meta = Data(#"{"payload":{"cwd":"/tmp/demo"}}"#.utf8)
    private let usage = #"{"timestamp":"2023-11-14T22:13:19.000Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"limit_id":"codex","primary":{"used_percent":82,"window_minutes":300,"resets_at":1700001000},"secondary":{"used_percent":25,"window_minutes":10080,"resets_at":1699999999}}}}"#

    func testWindowsAndPartialTail() throws {
        var result = CodexReading()
        result.add(head: meta, tail: Data(("cut\n" + usage + "\n{").utf8), id: "1", date: now, now: now)
        XCTAssertEqual(result.quotas.count, 1)
        XCTAssertEqual(try XCTUnwrap(result.quotas.first).remaining, 0.18, accuracy: 0.001)
        XCTAssertEqual(result.sessions.first?.state, .unknown)
        XCTAssertEqual(result.sessions.first?.title, "#odex-1")
    }

    func testTurns() {
        let complete = #"{"type":"event_msg","payload":{"type":"task_complete","last_agent_message":"ok"}}"#
        let start = #"{"type":"event_msg","payload":{"type":"task_started"}}"#
        let abort = #"{"type":"event_msg","payload":{"type":"turn_aborted"}}"#
        var result = CodexReading()
        for (i, lines) in [[complete], [complete, start], [start, abort]].enumerated() {
            result.add(head: meta, tail: Data(lines.joined(separator: "\n").utf8), id: String(i), date: now, now: now)
        }
        XCTAssertEqual(result.sessions.map(\.state), [.waiting, .working, .cancelled])
        XCTAssertEqual(Set(result.sessions.map(\.id)).count, 3)
    }

    func testQuestionAndFailure() {
        let question = #"{"type":"assistant","cwd":"/tmp/demo","message":{"stop_reason":"tool_use","content":[{"type":"tool_use","name":"AskUserQuestion"}]}}"#
        let error = #"{"type":"assistant","cwd":"/tmp/demo","isApiErrorMessage":true,"message":{"stop_reason":"end_turn"}}"#
        for (line, expected) in [(question, ClaudeSession.State.question), (error, .failed)] {
            XCTAssertEqual(ClaudeSessions.parse(tail: Data(line.utf8), id: "a", modified: now, now: now)?.state, expected)
        }
    }
}

extension DeveloperTests {
    func testChatTitleAndEventAge() {
        let lines = """
        {"type":"assistant","timestamp":"2023-11-14T19:00:00Z","message":{"stop_reason":"end_turn"}}
        {"type":"custom-title","customTitle":"Earlier"}
        {"type":"custom-title","customTitle":"New name"}
        """
        let chat = ClaudeSessions.parse(tail: Data(lines.utf8), id: "1", modified: now, now: now)
        XCTAssertEqual(chat?.title, "New name")
        XCTAssertEqual(chat?.state, .idle)
    }

    func testCodexQuestionAndAnswer() {
        var result = CodexReading()
        let question = #"{"type":"response_item","payload":{"type":"function_call","name":"request_user_input"}}"#
        let answer = #"{"type":"response_item","payload":{"type":"function_call_output"}}"#
        result.add(head: meta, tail: Data(question.utf8), id: "1", date: now, now: now, title: "Design")
        result.add(head: meta, tail: Data((question + "\n" + answer).utf8), id: "2", date: now, now: now, title: "Tests")
        XCTAssertEqual(result.sessions.map(\.state), [.question, .working])
        XCTAssertEqual(result.sessions.map(\.title), ["Design", "Tests"])
    }

    func testClaudeWindow() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let dir = root.appendingPathComponent(".claude/yanbox")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let data = #"{"five_hour":{"used_percentage":67,"resets_at":1700000100},"seven_day":null}"#
        try Data(data.utf8).write(to: dir.appendingPathComponent("limits.json"))
        let reading = ClaudeLimits.read(root: root, now: now)
        XCTAssertEqual(try XCTUnwrap(reading.quotas.first).remaining, 0.33, accuracy: 0.001)
        XCTAssertTrue(ClaudeLimits.read(root: root, now: now.addingTimeInterval(100)).quotas.isEmpty)
    }
}

extension DeveloperTests {
    func testCodexIndependentReaders() {
        let event = #"{"type":"event_msg","payload":{"type":"task_started"}}"#
        let tail = Data((event + "\n" + usage).utf8)
        var chats = CodexReading()
        chats.add(head: meta, tail: tail, id: "1", date: now, now: now, limits: false)
        XCTAssertEqual(chats.sessions.count, 1)
        XCTAssertNil(chats.measured)
        var limits = CodexReading()
        limits.add(head: Data(), tail: tail, id: "2", date: now, now: now, chats: false)
        XCTAssertEqual(limits.quotas.count, 1)
        XCTAssertTrue(limits.sessions.isEmpty)
    }
}

extension DeveloperTests {
    func testDesktopUsageIsScopedAndExpires() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let dir = root.appendingPathComponent("Library/Application Support/Claude")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let history = """
        {"version":2,"samples":[
          {"t":1699999999000,"org":"other","u":{"fh":1,"sd":1}},
          {"t":1699999998000,"org":"active","u":{"fh":15,"sd":65}},
          {"t":1699999999000,"org":"active","u":{}},
          {"t":1699999990000,"org":"active","u":{"fh":10,"sd":25}}
        ]}
        """
        try Data(history.utf8).write(to: dir.appendingPathComponent("plan-usage-history.json"))
        XCTAssertTrue(ClaudeLimits.read(root: root, now: now).quotas.isEmpty)
        try Data(#"{"oauthAccount":{"organizationUuid":"active"}}"#.utf8).write(to: root.appendingPathComponent(".claude.json"))
        let sample = ClaudeLimits.read(root: root, now: now)
        XCTAssertEqual(sample.measured, now.addingTimeInterval(-2))
        XCTAssertEqual(sample.quotas.map(\.remaining), [0.85, 0.35])
        XCTAssertTrue(sample.quotas.allSatisfy { $0.reset == nil })
        // The 5-hour window keeps its place without a value while the weekly one is current.
        let later = ClaudeLimits.read(root: root, now: now.addingTimeInterval(18000)).quotas
        XCTAssertEqual(later.map(\.minutes), [300, 10080])
        XCTAssertEqual(later.map(\.expired), [true, false])
        XCTAssertTrue(ClaudeLimits.read(root: root, now: now.addingTimeInterval(604800)).quotas.isEmpty)
    }

    func testNewestSourceWins() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let cli = root.appendingPathComponent(".claude/yanbox/limits.json")
        let desktop = root.appendingPathComponent("Library/Application Support/Claude/plan-usage-history.json")
        for file in [cli, desktop] {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try Data(#"{"version":2,"samples":[{"t":1699999998000,"org":"one","u":{"fh":40,"sd":110}}]}"#.utf8).write(to: desktop)
        try Data(#"{"five_hour":{"used_percentage":10,"resets_at":1700000300}}"#.utf8).write(to: cli)
        for age in [-4.0, -1.0] {
            try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(age)], ofItemAtPath: cli.path)
            let result = ClaudeLimits.read(root: root, now: now)
            XCTAssertEqual(result.quotas.map(\.remaining), [age == -4 ? 0.6 : 0.9])
        }
    }
}

extension DeveloperTests {
    func testAccountSwitchInSameOrganization() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let dir = root.appendingPathComponent("Library/Application Support/Claude")
        let cache = root.appendingPathComponent("Library/Caches/io.github.yanbox.Yanbox")
        let cli = root.appendingPathComponent(".claude/yanbox/limits.json")
        for folder in [dir, cli.deletingLastPathComponent()] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        func select(_ id: String) throws {
            let account = #"{"lastKnownAccountUuid":"\#(id)","lastActiveOrgUuid":"org"}"#
            try Data(account.utf8).write(to: dir.appendingPathComponent("config.json"))
        }
        try select("desktop")
        try Data(#"{"oauthAccount":{"accountUuid":"terminal","organizationUuid":"org"}}"#.utf8)
            .write(to: root.appendingPathComponent(".claude.json"))
        try Data(#"{"five_hour":{"used_percentage":90,"resets_at":1700000500}}"#.utf8).write(to: cli)
        let file = dir.appendingPathComponent("plan-usage-history.json")
        try Data(#"{"version":2,"samples":[{"t":1699999999000,"org":"org","u":{"fh":1}}]}"#.utf8).write(to: file)
        XCTAssertTrue(ClaudeLimits.read(root: root, now: now).quotas.isEmpty)
        // Choosing the terminal shows its own account. Choosing the app never does.
        XCTAssertEqual(try XCTUnwrap(ClaudeLimits.read(root: root, now: now, source: .terminal).quotas.first).remaining, 0.1, accuracy: 0.001)
        XCTAssertTrue(ClaudeLimits.read(root: root, now: now, source: .app).quotas.isEmpty)
        let observation = """
        {"account":{"lastKnownAccountUuid":"desktop","lastActiveOrgUuid":"org"},"measured":1700000001,
         "windows":{"five_hour":{"used_percentage":30,"resets_at":1700000600}}}
        """
        try Data(observation.utf8).write(to: cache.appendingPathComponent("claude-observation.json"))
        let result = ClaudeLimits.read(root: root, now: now.addingTimeInterval(2))
        XCTAssertTrue(result.desktopSnapshot)
        XCTAssertEqual(result.quotas.map(\.remaining), [0.7])
        try Data(#"{"version":2,"samples":[{"t":1700000003000,"org":"org","u":{"fh":50}}]}"#.utf8).write(to: file)
        XCTAssertEqual(ClaudeLimits.read(root: root, now: now.addingTimeInterval(4)).quotas.map(\.remaining), [0.5])
        try select("another")
        XCTAssertTrue(ClaudeLimits.read(root: root, now: now.addingTimeInterval(5)).quotas.isEmpty)
        try select("desktop")
        XCTAssertTrue(ClaudeLimits.read(root: root, now: now.addingTimeInterval(6)).quotas.isEmpty)
    }
}

extension DeveloperTests {
    /// Changing cards cancels a read halfway. A lazy chain that read each file twice crashed here.
    func testCancellingAChatReadIsSafe() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let dir = root.appendingPathComponent("project")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let line = #"{"type":"assistant","message":{"stop_reason":"end_turn","content":[]}}"# + "\n"
        for i in 0..<8 { try Data(line.utf8).write(to: dir.appendingPathComponent("\(i).jsonl")) }
        XCTAssertEqual(ClaudeSessions.recent(root: root).count, 5)
        for i in 0..<400 {
            let task = Task.detached { ClaudeSessions.recent(root: root).count }
            try await Task.sleep(for: .microseconds(i * 5))
            task.cancel()
            let count = await task.value
            XCTAssertLessThanOrEqual(count, 5)
        }
    }
}
