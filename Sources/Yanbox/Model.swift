import Foundation
import Observation
import YanboxCore

/// Picks the Turkish text on a Turkish system, English everywhere else.
let isTurkish = Locale.preferredLanguages.first?.hasPrefix("tr") ?? false
func L(_ en: String, _ tr: String) -> String { isTurkish ? tr : en }

enum CardKind: String, CaseIterable, Identifiable {
    case clock, cpu, memory, network, claude, processes, disk, battery
    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: L("Clock", "Saat")
        case .cpu: L("CPU", "İşlemci")
        case .memory: L("Memory", "Bellek")
        case .network: L("Network", "Ağ")
        case .claude: L("Claude Code", "Claude Code")
        case .processes: L("Top processes", "En yoğun işlemler")
        case .disk: L("Disk", "Disk")
        case .battery: L("Battery", "Pil")
        }
    }

    var symbol: String {
        switch self {
        case .clock: "clock"
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .network: "arrow.up.arrow.down"
        case .claude: "sparkles"
        case .processes: "list.number"
        case .disk: "internaldrive"
        case .battery: "battery.75percent"
        }
    }
}

struct Sample: Sendable {
    var cpu: Double?
    var memoryUsed: UInt64?
    var disk: (used: Int64, total: Int64)?
    var down: Double?
    var up: Double?
    var battery: BatteryState?
    var processes: [ProcessUsage]?
    var sessions: [ClaudeSession]?
}

/// Reads the system off the main thread and keeps the previous counters needed for rates.
actor Sampler {
    private var ticks: CPUTicks?
    private var net: (counters: [String: NetCounters], at: ContinuousClock.Instant)?
    private var round = 0

    func sample() -> Sample {
        var s = Sample()
        if let t = Metrics.cpuTicks() {
            if let old = ticks { s.cpu = t.load(since: old) }
            ticks = t
        }
        let counters = Metrics.netCounters(), now = ContinuousClock.now
        if let old = net {
            let d = Metrics.netDelta(from: old.counters, to: counters)
            let c = old.at.duration(to: now).components
            let seconds = Double(c.seconds) + Double(c.attoseconds) / 1e18
            // After sleep the average over the gap says nothing about now.
            if seconds > 0, seconds < 10 {
                s.down = Double(d.down) / seconds
                s.up = Double(d.up) / seconds
            }
        }
        net = (counters, now)
        s.memoryUsed = Metrics.memoryUsed()
        s.battery = Metrics.battery()
        // The costlier readings run every third round (6 s).
        if round % 3 == 0 {
            s.disk = Metrics.disk()
            s.processes = Metrics.topProcesses()
            s.sessions = ClaudeSessions.recent()
        }
        round += 1
        return s
    }
}

@MainActor @Observable
final class DashboardModel {
    static let historyLength = 60

    var cpu = 0.0
    var cpuHistory: [Double] = []
    var memoryUsed: UInt64 = 0
    var memoryTotal = ProcessInfo.processInfo.physicalMemory
    var disk: (used: Int64, total: Int64) = (0, 0)
    var down = 0.0
    var up = 0.0
    var downHistory: [Double] = []
    var battery: BatteryState?
    var processes: [ProcessUsage] = []
    var sessions: [ClaudeSession] = []

    private let sampler = Sampler()
    private var task: Task<Void, Never>?

    func start() {
        guard task == nil else { return }
        task = Task { [weak self, sampler] in
            while !Task.isCancelled {
                let s = await sampler.sample()
                self?.apply(s)
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func apply(_ s: Sample) {
        if let v = s.cpu { cpu = v; push(v, to: &cpuHistory) }
        if let v = s.memoryUsed { memoryUsed = v }
        if let v = s.disk { disk = v }
        if let v = s.down { down = v; push(v, to: &downHistory) }
        if let v = s.up { up = v }
        battery = s.battery
        if let v = s.processes { processes = v }
        if let v = s.sessions { sessions = v }
    }

    private func push(_ v: Double, to history: inout [Double]) {
        history.append(v)
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }
    }

    static func demo() -> DashboardModel {
        let m = DashboardModel()
        m.cpu = 0.34
        m.cpuHistory = (0..<60).map { (i: Int) -> Double in
            let t = Double(i)
            return 0.3 + 0.18 * sin(t / 5) + 0.06 * sin(t * 1.7)
        }
        m.memoryTotal = 24 << 30
        m.memoryUsed = 15 << 30
        m.disk = (312_000_000_000, 494_000_000_000)
        m.down = 4_200_000
        m.up = 380_000
        m.downHistory = (0..<60).map { (i: Int) -> Double in 3e6 + 2e6 * sin(Double(i) / 4) }
        m.battery = BatteryState(percent: 86, isCharging: true, onAC: true)
        m.processes = [("Xcode", 84.2), ("WindowServer", 21.7), ("Safari", 12.4), ("Music", 4.1), ("Finder", 1.3)]
            .map { ProcessUsage(name: $0.0, cpu: $0.1) }
        let now = Date()
        m.sessions = [
            ClaudeSession(id: "1", project: "web-shop", state: .waiting, lastActivity: now.addingTimeInterval(-90)),
            ClaudeSession(id: "2", project: "api-server", state: .working, lastActivity: now),
            ClaudeSession(id: "3", project: "blog", state: .idle, lastActivity: now.addingTimeInterval(-7000)),
        ]
        return m
    }
}

@MainActor @Observable
final class AppSettings {
    private let store: UserDefaults
    private var hidden: Set<String> { didSet { store.set(Array(hidden), forKey: "hiddenCards") } }
    private var order: [CardKind] { didSet { store.set(order.map(\.rawValue), forKey: "cardOrder") } }
    private(set) var sizes: [CardKind: CardSize] {
        didSet {
            let plain = sizes.map { ($0.key.rawValue, [$0.value.width, $0.value.height]) }
            store.set(Dictionary(uniqueKeysWithValues: plain), forKey: "cardSizes")
        }
    }
    var displayID: String? { didSet { store.set(displayID, forKey: "displayID") } }
    var onlyWithSecondDisplay: Bool { didSet { store.set(onlyWithSecondDisplay, forKey: "onlyWithSecondDisplay") } }
    var alwaysOnTop: Bool { didSet { store.set(alwaysOnTop, forKey: "alwaysOnTop") } }

    // Not saved: the panel always opens in its normal state.
    var isEditing = false { didSet { if !isEditing { selected = nil } } }
    var selected: CardKind?

    init(store: UserDefaults = .standard) {
        self.store = store
        hidden = Set(store.stringArray(forKey: "hiddenCards") ?? [])
        // Cards added in a later version are missing from the saved order, so they go to the end.
        let saved = (store.stringArray(forKey: "cardOrder") ?? []).compactMap(CardKind.init)
        order = saved + CardKind.allCases.filter { !saved.contains($0) }
        var sizes: [CardKind: CardSize] = [:]
        for (key, value) in store.dictionary(forKey: "cardSizes") as? [String: [Int]] ?? [:] {
            if let card = CardKind(rawValue: key), value.count == 2 { sizes[card] = CardSize(width: value[0], height: value[1]) }
        }
        self.sizes = sizes
        displayID = store.string(forKey: "displayID")
        onlyWithSecondDisplay = store.object(forKey: "onlyWithSecondDisplay") as? Bool ?? true
        alwaysOnTop = store.bool(forKey: "alwaysOnTop")
    }

    func cards(hasBattery: Bool) -> [CardKind] {
        order.filter { !hidden.contains($0.rawValue) && ($0 != .battery || hasBattery) }
    }

    func removedCards(hasBattery: Bool) -> [CardKind] {
        CardKind.allCases.filter { hidden.contains($0.rawValue) && ($0 != .battery || hasBattery) }
    }

    func isShown(_ card: CardKind) -> Bool { !hidden.contains(card.rawValue) }

    func setShown(_ card: CardKind, _ shown: Bool) {
        if shown { hidden.remove(card.rawValue) } else { hidden.insert(card.rawValue) }
        if !shown, selected == card { selected = nil }
    }

    /// nil gives the width back to the automatic layout.
    func setWidth(_ width: Int?, of card: CardKind) {
        sizes[card] = width.map { CardSize(width: $0, height: sizes[card]?.height ?? 1) }
    }

    func toggleTall(_ card: CardKind) {
        let size = sizes[card] ?? CardSize(width: 1, height: 1)
        sizes[card] = CardSize(width: size.width, height: size.height == 2 ? 1 : 2)
    }

    /// Puts the card where the target card is; the cards between them shift over.
    func move(_ card: CardKind, to target: CardKind) {
        guard card != target, let from = order.firstIndex(of: card), let to = order.firstIndex(of: target) else { return }
        order.remove(at: from)
        order.insert(card, at: to)
    }

    func resetLayout() {
        hidden = []
        order = CardKind.allCases
        sizes = [:]
        selected = nil
    }
}
