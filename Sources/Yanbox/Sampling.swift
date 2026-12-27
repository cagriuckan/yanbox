import Foundation
import YanboxCore

enum Source: Hashable, Sendable {
    case cpu, network, memory, battery, disk, processes
    case claudeChats, claudeLimits, codexChats, codexLimits

    var interval: Int {
        switch self {
        case .disk, .processes: 6
        case .claudeChats, .claudeLimits, .codexChats, .codexLimits: 2
        default: 1
        }
    }
}

struct SamplingPlan: Equatable, Sendable {
    var sources: Set<Source> = []
    var github = false

    mutating func include(_ kind: CardKind, filter: ProviderFilter) {
        switch kind {
        case .clock, .group: break // TimelineView owns its minute timer.
        case .github: github = true
        case .cpu: sources.insert(.cpu)
        case .memory: sources.insert(.memory)
        case .network: sources.insert(.network)
        case .battery: sources.insert(.battery)
        case .disk: sources.insert(.disk)
        case .processes: sources.insert(.processes)
        case .claude, .limits:
            if filter != .codex { sources.insert(kind == .limits ? .claudeLimits : .claudeChats) }
            if filter != .claude { sources.insert(kind == .limits ? .codexLimits : .codexChats) }
        }
    }
}

extension AppSettings {
    var samplingPlan: SamplingPlan {
        var plan = SamplingPlan()
        func include(_ card: CardID) {
            plan.include(card.kind, filter: filter(for: card))
            for child in visibleChildren(card) { include(child) }
        }
        for card in cards(hasBattery: hasBattery) { include(card) }
        return plan
    }
}

actor Sampler {
    private var ticks: CPUTicks?
    private var net: (counters: [String: NetCounters], at: ContinuousClock.Instant)?

    func sample(_ due: Set<Source>) -> Sample {
        var s = Sample()
        guard !Task.isCancelled else { return s }
        if due.contains(.cpu), let t = Metrics.cpuTicks() {
            if let old = ticks { s.cpu = t.load(since: old) }
            ticks = t
        }
        if due.contains(.network) {
            let counters = Metrics.netCounters(), now = ContinuousClock.now
            if let old = net {
                let d = Metrics.netDelta(from: old.counters, to: counters)
                let c = old.at.duration(to: now).components
                let seconds = Double(c.seconds) + Double(c.attoseconds) / 1e18
                if seconds > 0, seconds < 10 {
                    s.down = Double(d.down) / seconds
                    s.up = Double(d.up) / seconds
                }
            }
            net = (counters, now)
        }
        if due.contains(.memory) { s.memoryUsed = Metrics.memoryUsed() }
        if due.contains(.battery) { s.battery = Metrics.battery() }
        if due.contains(.disk) { s.disk = Metrics.disk() }
        if due.contains(.processes), !Task.isCancelled { s.processes = Metrics.topProcesses() }
        if due.contains(.claudeLimits), !Task.isCancelled {
            s.claudeLimits = Dictionary(uniqueKeysWithValues: ClaudeSource.allCases.map { ($0, ClaudeLimits.read(source: $0)) })
        }
        let chats = due.contains(.codexChats)
        let limits = due.contains(.codexLimits)
        if (chats || limits) && !Task.isCancelled {
            s.codex = CodexReading.recent(chats: chats, limits: limits)
        }
        if (chats || due.contains(.claudeChats)) && !Task.isCancelled {
            let claude = due.contains(.claudeChats) ? ClaudeSessions.recent() : []
            s.sessions = (claude + (s.codex?.sessions ?? [])).sorted {
                if $0.state == $1.state { return $0.lastActivity > $1.lastActivity }
                return $0.state.rawValue < $1.state.rawValue
            }
        }
        return s
    }
}
