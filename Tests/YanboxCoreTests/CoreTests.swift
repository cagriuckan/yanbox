import XCTest
@testable import YanboxCore

final class CoreTests: XCTestCase {
    let builtin = DisplayInfo(id: "a", name: "Built-in", isBuiltin: true)
    let dell = DisplayInfo(id: "b", name: "Dell", isBuiltin: false)

    func testDisplayPicker() {
        XCTAssertEqual(DisplayPicker.pick(from: [dell, builtin], preferredID: nil, onlyWithSecondDisplay: true), builtin)
        XCTAssertNil(DisplayPicker.pick(from: [builtin], preferredID: nil, onlyWithSecondDisplay: true))
        XCTAssertEqual(DisplayPicker.pick(from: [builtin], preferredID: nil, onlyWithSecondDisplay: false), builtin)
        // Lid closed: never take over the only working display.
        XCTAssertNil(DisplayPicker.pick(from: [dell], preferredID: nil, onlyWithSecondDisplay: false))
        XCTAssertEqual(DisplayPicker.pick(from: [dell, builtin], preferredID: "b", onlyWithSecondDisplay: true), dell)
        XCTAssertNil(DisplayPicker.pick(from: [dell, builtin], preferredID: "gone", onlyWithSecondDisplay: true))
    }

    func testCPULoadSurvivesWrap() {
        XCTAssertEqual(CPUTicks(busy: 30, idle: 70).load(since: CPUTicks(busy: 0, idle: 0)), 0.3, accuracy: 0.001)
        XCTAssertEqual(CPUTicks(busy: 9, idle: 90).load(since: CPUTicks(busy: .max, idle: 0)), 0.1, accuracy: 0.001)
        XCTAssertEqual(CPUTicks(busy: 5, idle: 5).load(since: CPUTicks(busy: 5, idle: 5)), 0)
    }

    func testNetDelta() {
        let old = ["en0": NetCounters(received: .max - 9, sent: 100), "en1": NetCounters(received: 500, sent: 500)]
        let new = ["en0": NetCounters(received: 10, sent: 150), "en1": NetCounters(received: 0, sent: 0),
                   "en2": NetCounters(received: 999, sent: 999)]
        let d = Metrics.netDelta(from: old, to: new)
        XCTAssertEqual(d.down, 20)
        XCTAssertEqual(d.up, 50)
    }

    func testProcessesAreSummedByName() {
        let r = Metrics.parseProcesses("  9.5 Safari Helper\n 50.0 Xcode\n 45.0 Safari Helper\nbad\n", limit: 2)
        XCTAssertEqual(r, [ProcessUsage(name: "Safari Helper", cpu: 54.5), ProcessUsage(name: "Xcode", cpu: 50)])
    }

    func testClaudeStates() {
        let now = Date()
        func state(_ json: String, age: TimeInterval) -> ClaudeSession? {
            ClaudeSessions.parse(tail: Data(("{cut line\n" + json + "\n{\"type\":\"last-prompt\"}\n").utf8), id: "x",
                                 modified: now.addingTimeInterval(-age), now: now)
        }
        let done = #"{"type":"assistant","cwd":"/a/demo","message":{"stop_reason":"end_turn"}}"#
        let tool = #"{"type":"assistant","cwd":"/a/demo","message":{"stop_reason":"tool_use"}}"#
        let user = #"{"type":"user","cwd":"/a/demo","message":{}}"#
        XCTAssertEqual(state(done, age: 5)?.state, .waiting)
        XCTAssertEqual(state(done, age: 5)?.project, "demo")
        XCTAssertEqual(state(done, age: 7200)?.state, .idle)
        XCTAssertEqual(state(tool, age: 60)?.state, .working)
        XCTAssertEqual(state(tool, age: 1200)?.state, .idle)
        XCTAssertEqual(state(user, age: 5)?.state, .working)
        XCTAssertNil(state(#"{"type":"system"}"#, age: 5))
    }

    func testLiveReadingsAreSane() throws {
        XCTAssertNotNil(Metrics.cpuTicks())
        let mem = try XCTUnwrap(Metrics.memoryUsed())
        XCTAssertGreaterThan(mem, 0)
        XCTAssertLessThanOrEqual(mem, ProcessInfo.processInfo.physicalMemory)
        let disk = try XCTUnwrap(Metrics.disk())
        XCTAssertGreaterThan(disk.used, 0)
        XCTAssertLessThan(disk.used, disk.total)
        XCTAssertFalse(Metrics.topProcesses().isEmpty)
    }
}
