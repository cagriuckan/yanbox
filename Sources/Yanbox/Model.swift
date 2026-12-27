import Foundation
import Observation
import YanboxCore

/// English is the default even on a Turkish Mac.
let isTurkish = CommandLine.arguments.contains("--tr") || UserDefaults.standard.string(forKey: "interfaceLanguage") == "tr"
let appLocale = Locale(identifier: isTurkish ? "tr_TR" : "en_GB")
func L(_ en: String, _ tr: String) -> String { isTurkish ? tr : en }

enum CardKind: String, CaseIterable, Identifiable {
    case limits, claude, github, clock, cpu, memory, network, processes, disk, battery, group
    var id: String { rawValue }

    var title: String {
        switch self {
        case .group: L("Group", "Grup")
        case .clock: L("Clock", "Saat")
        case .cpu: L("CPU", "İşlemci")
        case .memory: L("Memory", "Bellek")
        case .network: L("Network", "Ağ")
        case .claude: L("AI chats", "AI sohbetleri")
        case .limits: L("AI limits · remaining", "AI limitleri · kalan")
        case .github: "GitHub"
        case .processes: L("Top processes", "En yoğun işlemler")
        case .disk: L("Disk", "Disk")
        case .battery: L("Battery", "Pil")
        }
    }

    var symbol: String {
        switch self {
        case .group: "square.stack.3d.up"
        case .clock: "clock"
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .network: "arrow.up.arrow.down"
        case .claude: "sparkles"
        case .limits: "gauge.with.dots.needle.50percent"
        case .github: "arrow.triangle.branch"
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
    var claudeLimits: [ClaudeSource: ClaudeLimits]?
    var codex: CodexReading?
    var sessions: [ClaudeSession]?
}

@MainActor @Observable
final class DashboardModel {
    static let historyLength = 60

    var cpu = 0.0
    var cpuHistory: [Double] = []
    var memoryUsed: UInt64 = 0
    var memoryTotal: UInt64 = 0
    var disk: (used: Int64, total: Int64) = (0, 0)
    var down = 0.0
    var up = 0.0
    var downHistory: [Double] = []
    var battery: BatteryState?
    var processes: [ProcessUsage] = []
    var sessions: [ClaudeSession] = []

    var claudeLimits: [ClaudeSource: ClaudeLimits] = [:]
    var quotas: [Quota] = []
    var measured: Date?
    var reviews: ReviewQueue?
    var githubError: String?
    var synced: Date?
    var demoMode = false
    var githubEnabled = false { didSet { refreshGitHub() } }
    var isSyncingGitHub: Bool { githubTask != nil }
    private var githubTask: Task<Void, Never>?

    private func refreshGitHub() {
        let enabled = githubEnabled && plan.github && !demoMode
        guard enabled != (githubTask != nil) else { return }
        githubTask?.cancel()
        githubTask = nil
        reviews = nil
        githubError = nil
        synced = nil
        guard enabled else { return }
        githubTask = Task { [weak self] in
            while !Task.isCancelled {
                let result: Result<ReviewQueue, Error>
                do { result = .success(try await ReviewQueue.fetch()) }
                catch { result = .failure(error) }
                guard !Task.isCancelled else { return }
                switch result {
                case .success(let queue):
                    self?.reviews = queue
                    self?.synced = Date()
                    self?.githubError = nil
                case .failure(let error):
                    self?.githubError = error as? ReviewQueue.Failure == .missing
                        ? L("Install GitHub CLI", "GitHub CLI yükle")
                        : L("Check connection and gh login", "Bağlantıyı ve gh oturumunu kontrol et")
                }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    @ObservationIgnored var onClaudeDemand: ((Bool) -> Void)?
    private var task: Task<Void, Never>?
    private(set) var plan = SamplingPlan()
    private weak var settings: AppSettings?
    var isPolling: Bool { task != nil }

    func start(settings: AppSettings) {
        self.settings = settings
        settings.onSamplingChange = { [weak self] in
            guard let self, let settings = self.settings else { return }
            self.configure(settings.samplingPlan)
        }
        configure(settings.samplingPlan)
    }

    func stop() {
        settings?.onSamplingChange = nil
        settings = nil
        configure(SamplingPlan())
    }

    private func configure(_ next: SamplingPlan) {
        let old = plan
        guard next != old else { return }
        plan = next
        refreshGitHub()
        let sources = next.sources
        guard sources != old.sources else { return }
        if sources.contains(.claudeLimits) != old.sources.contains(.claudeLimits) {
            onClaudeDemand?(sources.contains(.claudeLimits))
        }
        task?.cancel()
        task = nil
        if !sources.contains(.cpu) { cpuHistory = []; cpu = 0 }
        if !sources.contains(.network) { downHistory = []; down = 0; up = 0 }
        if !sources.contains(.codexLimits) { quotas = []; measured = nil }
        if !sources.contains(.claudeLimits) { claudeLimits = [:] }
        if !sources.contains(.codexChats) { sessions.removeAll { $0.tool == "Codex" } }
        if !sources.contains(.claudeChats) { sessions.removeAll { $0.tool == "Claude Code" } }
        guard let interval = sources.map(\.interval).min() else { return }
        if sources.contains(.memory) { memoryTotal = ProcessInfo.processInfo.physicalMemory }
        // Fresh rate counters avoid averaging over the time a card was closed.
        let sampler = Sampler()
        task = Task { [weak self] in
            var second = 0
            while !Task.isCancelled {
                let next = ContinuousClock.now.advanced(by: .seconds(interval))
                let due = sources.filter { second % $0.interval == 0 }
                let sample = await sampler.sample(due)
                guard !Task.isCancelled, let self else { return }
                self.apply(sample, due: due)
                second = (second + interval) % 6
                try? await Task.sleep(until: next, clock: .continuous)
            }
        }
    }

    private func apply(_ s: Sample, due: Set<Source>) {
        if let v = s.cpu { cpu = v; push(v, to: &cpuHistory) }
        if let v = s.memoryUsed { memoryUsed = v }
        if let v = s.disk { disk = v }
        if let v = s.down { down = v; push(v, to: &downHistory) }
        if let v = s.up { up = v }
        if due.contains(.battery) {
            battery = s.battery
            if battery == nil { settings?.hasBattery = false }
        }
        if let v = s.processes { processes = v }
        if let v = s.sessions { sessions = v }
        if due.contains(.codexLimits), let reading = s.codex {
            quotas = reading.quotas
            measured = reading.measured
        }
        if let readings = s.claudeLimits { claudeLimits = readings }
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
        m.demoMode = true
        m.sessions = [
            ClaudeSession(id: "1", title: L("Choose the panel layout", "Panel düzenini seç"), state: .question, lastActivity: now.addingTimeInterval(-240)),
            ClaudeSession(id: "2", title: L("Check the release notes", "Sürüm notlarını kontrol et"), state: .waiting, lastActivity: now.addingTimeInterval(-90), tool: "Codex"),
            ClaudeSession(id: "3", title: L("Add a usage chart", "Kullanım grafiği ekle"), state: .working, lastActivity: now, tool: "Codex"),
            ClaudeSession(id: "4", title: L("Test the new filters", "Yeni filtreleri test et"), state: .working, lastActivity: now)
        ]
        let claude = ClaudeLimits(quotas: [Quota(minutes: 300, remaining: 0.72, reset: now.addingTimeInterval(10000)),
                                           Quota(minutes: 10080, remaining: 0.45, reset: now.addingTimeInterval(495000))], measured: now)
        m.claudeLimits = Dictionary(uniqueKeysWithValues: ClaudeSource.allCases.map { ($0, claude) })
        m.measured = now
        m.quotas = [Quota(minutes: 300, remaining: 0.18, reset: now.addingTimeInterval(4800)),
                    Quota(minutes: 10080, remaining: 0.64, reset: now.addingTimeInterval(280000))]
        m.synced = now
        m.reviews = ReviewQueue(issueCount: 2, nodes: [48, 51].map { n in
            Review(number: n, url: URL(string: "https://example.org/\(n)")!, repository: .init(name: "Yanbox"),
                   commits: .init(nodes: [.init(commit: .init(statusCheckRollup: .init(state: n == 48 ? "FAILURE" : "SUCCESS")))]))
        })
        return m
    }
}

@MainActor @Observable
final class AppSettings {
    private let store: UserDefaults
    @ObservationIgnored var onSamplingChange: (() -> Void)?
    var autoHideBar: Bool {
        didSet { store.set(autoHideBar, forKey: "autoHideBar") }
    }
    var theme: PanelTheme {
        didSet { store.set(theme.rawValue, forKey: "panelTheme") }
    }
    @ObservationIgnored var onLevelChange: (() -> Void)?
    private var appearances: [String: CardAppearance] {
        didSet {
            if let data = try? JSONEncoder().encode(appearances) {
                store.set(data, forKey: "cardAppearances")
            }
        }
    }

    func appearance(for card: CardID) -> CardAppearance {
        appearances[card.rawValue] ?? CardAppearance()
    }

    func setAppearance(_ appearance: CardAppearance, for card: CardID) {
        guard order.contains(card) else { return }
        appearances[card.rawValue] = appearance == CardAppearance() ? nil : appearance
    }

    private var styles: [String: String] {
        didSet { store.set(styles, forKey: "limitStyles") }
    }

    func limitStyle(for card: CardID) -> LimitStyle {
        LimitStyle(rawValue: styles[card.rawValue] ?? "") ?? .rings
    }

    private var claudeSources: [String: String] {
        didSet { store.set(claudeSources, forKey: "claudeSources") }
    }

    func claudeSource(for card: CardID) -> ClaudeSource {
        ClaudeSource(rawValue: claudeSources[card.rawValue] ?? "") ?? .automatic
    }

    func setClaudeSource(_ source: ClaudeSource, for card: CardID) {
        guard card.kind == .limits else { return }
        claudeSources[card.rawValue] = source.rawValue
    }

    func toggleLimitStyle(for card: CardID) {
        guard card.kind == .limits else { return }
        styles[card.rawValue] = limitStyle(for: card).alternate.rawValue
    }

    private var filters: [String: String] {
        didSet { store.set(filters, forKey: "providerFilters") }
    }

    func filter(for card: CardID) -> ProviderFilter {
        ProviderFilter(rawValue: filters[card.rawValue] ?? "") ?? .all
    }

    func setFilter(_ filter: ProviderFilter, for card: CardID) {
        guard card.kind.filterable else { return }
        filters[card.rawValue] = filter.rawValue
        onSamplingChange?()
    }

    @discardableResult
    func duplicate(_ card: CardID) -> CardID? {
        guard card.kind.filterable, let index = order.firstIndex(of: card) else { return nil }
        let copy = CardID(card.kind, copy: true)
        order.insert(copy, at: index + 1)
        sizes[copy] = sizes[card]
        appearances[copy.rawValue] = appearances[card.rawValue]
        styles[copy.rawValue] = styles[card.rawValue]
        claudeSources[copy.rawValue] = claudeSources[card.rawValue]
        setFilter(filter(for: card), for: copy)
        if isEditing { selected = copy }
        return copy
    }

    // Unknown until the battery card is first requested, including as a slide.
    var hasBattery = true { didSet { if hasBattery != oldValue { onSamplingChange?() } } }

    // A saved child ID marks a slider and keeps its selection stable across reordering.
    private var slides: [String: String] {
        didSet { store.set(slides, forKey: "groupSlides") }
    }

    /// Which way the last slide change went: 1 for later, -1 for earlier.
    @ObservationIgnored var slideDirections: [CardID: Int] = [:]

    func isSlider(_ group: CardID) -> Bool { slides[group.rawValue] != nil }

    func setSlider(_ enabled: Bool, for group: CardID) {
        guard let first = groups[group]?.first, enabled != isSlider(group) else { return }
        slides[group.rawValue] = enabled ? (availableChildren(group).first ?? first).rawValue : nil
        onSamplingChange?()
    }

    func selectSlide(_ child: CardID, in group: CardID) {
        guard isSlider(group), availableChildren(group).contains(child),
              slides[group.rawValue] != child.rawValue else { return }
        let items = availableChildren(group), old = visibleChildren(group).first
        slideDirections[group] = (items.firstIndex(of: child) ?? 0) < (old.flatMap(items.firstIndex) ?? 0) ? -1 : 1
        slides[group.rawValue] = child.rawValue
        onSamplingChange?()
    }

    func availableChildren(_ group: CardID) -> [CardID] {
        (groups[group] ?? []).filter { visible($0, hasBattery: hasBattery) }
    }

    func visibleChildren(_ group: CardID) -> [CardID] {
        let items = availableChildren(group)
        guard let selected = slides[group.rawValue], let first = items.first else { return items }
        return [items.first { $0.rawValue == selected } ?? first]
    }

    private(set) var groups: [CardID: [CardID]] = [:] {
        didSet {
            let saved = groups.map { ($0.key.rawValue, $0.value.map(\.rawValue)) }
            store.set(Dictionary(uniqueKeysWithValues: saved), forKey: "coreGroups")
        }
    }
    var libraryCards: [CardID] { order.filter { !$0.isCopy } }

    func parent(of card: CardID) -> CardID? {
        groups.first(where: { $0.value.contains(card) })?.key
    }

    @discardableResult
    func group(_ first: CardID, with other: CardID, slider: Bool = false) -> CardID? {
        guard first != other, first.kind.canGroup, other.kind.canGroup,
              parent(of: first) == nil, parent(of: other) == nil,
              let index = order.firstIndex(of: first), order.contains(other) else { return nil }
        let container: CardID
        if first.kind == .group {
            container = first
            groups[container, default: []].append(other)
        } else {
            container = CardID(.group, copy: true)
            order.insert(container, at: index)
            groups[container] = [first, other]
            sizes[container] = sizes[first]
            if slider { slides[container.rawValue] = first.rawValue }
        }
        hidden.remove(other.rawValue)
        hidden.remove(first.rawValue)
        if isEditing { selected = container }
        onSamplingChange?()
        return container
    }

    func moveChild(_ child: CardID, by offset: Int) {
        guard let group = parent(of: child), var items = groups[group],
              let index = items.firstIndex(of: child), items.indices.contains(index + offset) else { return }
        // Step over hidden members, otherwise the move looks like it did nothing.
        var target = index + offset
        while items.indices.contains(target), !visible(items[target], hasBattery: hasBattery) { target += offset }
        if !items.indices.contains(target) { target = index + offset }
        items.remove(at: index)
        items.insert(child, at: target)
        groups[group] = items
        onSamplingChange?()
    }

    func detach(_ child: CardID) {
        guard let parent = parent(of: child), let items = groups[parent] else { return }
        if items.count <= 2 { ungroup(parent); return }
        groups[parent] = items.filter { $0 != child }
        if slides[parent.rawValue] == child.rawValue { slides[parent.rawValue] = groups[parent]?.first?.rawValue }
        // Leaving a nested group moves the card up one level, as dissolving a pair does.
        if let outer = self.parent(of: parent), let index = groups[outer]?.firstIndex(of: parent) {
            groups[outer]?.insert(child, at: index + 1)
        } else {
            order.removeAll { $0 == child }
            order.insert(child, at: (order.firstIndex(of: parent) ?? 0) + 1)
        }
        onSamplingChange?()
    }

    func ungroup(_ group: CardID) {
        guard let items = groups[group] else { return }
        if let outer = parent(of: group), let index = groups[outer]?.firstIndex(of: group) {
            if slides[outer.rawValue] == group.rawValue {
                slides[outer.rawValue] = (visibleChildren(group).first ?? items[0]).rawValue
            }
            groups[outer]?.replaceSubrange(index...index, with: items)
        } else {
            order.removeAll { items.contains($0) }
            if let index = order.firstIndex(of: group) { order.insert(contentsOf: items, at: index) }
        }
        slides[group.rawValue] = nil
        groups[group] = nil
        order.removeAll { $0 == group }
        sizes[group] = nil
        appearances[group.rawValue] = nil
        hidden.remove(group.rawValue)
        if selected == group { selected = nil }
        onSamplingChange?()
    }

    private var gridShape: [Int] { didSet { store.set(gridShape, forKey: "gridShape") } }

    func gridLayout(sizes: [CardSize?], size: CGSize) -> BentoLayout {
        let matches = gridShape.count == 3 && gridShape[0] == sizes.count &&
            gridShape[1] == (size.width < size.height ? 1 : 0)
        return BentoLayout(sizes: sizes, width: size.width, height: size.height,
                           preferredColumns: matches ? gridShape[2] : nil)
    }

    func applyDrop(_ plan: GridDrop.Plan, cards: [CardID], layout: BentoLayout, size: CGSize) {
        let visible = Set(cards)
        let slots = order.indices.filter { visible.contains(order[$0]) }
        guard slots.map({ order[$0] }) == cards, plan.order.count == cards.count else { return }
        if layout.shape != plan.layout.shape {
            gridShape = [cards.count, size.width < size.height ? 1 : 0, plan.layout.shape]
        }
        var updated = order
        for (slot, index) in zip(slots, plan.order) { updated[slot] = cards[index] }
        if updated != order { order = updated }
    }

    /// Saves a layout made by moving the line between cards.
    func applyMove(_ moved: BentoLayout, from layout: BentoLayout, cards: [CardID], size: CGSize) {
        let slots = order.indices.filter { cards.contains(order[$0]) }
        guard moved != layout, slots.map({ order[$0] }) == cards, moved.cells.count == cards.count else { return }
        let result = moved.arrangement(from: layout, sizes: cards.map { sizes[$0] }, width: size.width, height: size.height)
        var updated = order
        for (slot, index) in zip(slots, result.order) { updated[slot] = cards[index] }
        if updated != order { order = updated }
        var chosen = sizes
        for (card, size) in zip(cards, result.sizes) { chosen[card] = size }
        sizes = chosen
    }

    private var hidden: Set<String> { didSet { store.set(Array(hidden), forKey: "hiddenCards") } }
    private var order: [CardID] { didSet { store.set(order.map(\.rawValue), forKey: "cardOrder") } }
    private(set) var sizes: [CardID: CardSize] {
        didSet {
            let plain = sizes.map { ($0.key.rawValue, [$0.value.width, $0.value.height]) }
            store.set(Dictionary(uniqueKeysWithValues: plain), forKey: "cardSpans")
        }
    }
    var displayID: String? { didSet { store.set(displayID, forKey: "displayID") } }
    var onlyWithSecondDisplay: Bool { didSet { store.set(onlyWithSecondDisplay, forKey: "onlyWithSecondDisplay") } }
    var alwaysOnTop: Bool { didSet { store.set(alwaysOnTop, forKey: "alwaysOnTop"); onLevelChange?() } }

    // Not saved: the panel always opens in its normal state.
    var isEditing = false { didSet { if !isEditing { selected = nil } } }
    var selected: CardID?

    /// Opens Customize with this card selected.
    func customize(_ card: CardID) {
        isEditing = true
        selected = card
    }

    init(store: UserDefaults = .standard) {
        self.store = store
        gridShape = store.array(forKey: "gridShape") as? [Int] ?? []
        autoHideBar = store.object(forKey: "autoHideBar") as? Bool ?? true
        theme = PanelTheme(rawValue: store.string(forKey: "panelTheme") ?? "") ?? .aurora
        appearances = store.data(forKey: "cardAppearances").flatMap {
            try? JSONDecoder().decode([String: CardAppearance].self, from: $0)
        } ?? [:]
        claudeSources = store.dictionary(forKey: "claudeSources") as? [String: String] ?? [:]
        styles = store.dictionary(forKey: "limitStyles") as? [String: String] ?? [:]
        filters = store.dictionary(forKey: "providerFilters") as? [String: String] ?? [:]
        hidden = Set(store.stringArray(forKey: "hiddenCards") ?? [])
        // Cards added in a later version are missing from the saved order, so they go to the end.
        var saved = (store.stringArray(forKey: "cardOrder") ?? []).compactMap(CardID.init(rawValue:))
        if !saved.contains(CardID(.limits)), let index = saved.firstIndex(of: CardID(.claude)) {
            saved.insert(CardID(.limits), at: index)
        }
        let restored = saved + CardKind.baseKinds.map { CardID($0) }.filter { !saved.contains($0) }
        let links = store.dictionary(forKey: "coreGroups") as? [String: [String]] ?? [:]
        var seen = Set<CardID>()
        var children = Set<CardID>()
        var tree: [CardID: [CardID]] = [:]
        let known = Set(restored)
        for group in restored where group.kind == .group {
            for raw in links[group.rawValue] ?? [] {
                guard let child = CardID(rawValue: raw), known.contains(child), child.kind.canGroup,
                      !children.contains(child), child != group else { continue }
                var ancestor: CardID? = group
                while let node = ancestor, node != child { ancestor = tree.first { $0.value.contains(node) }?.key }
                guard ancestor == nil else { continue }
                tree[group, default: []].append(child)
                children.insert(child)
            }
        }
        while let invalid = tree.first(where: { $0.value.count < 2 || $0.value.contains { $0.kind == .group && tree[$0] == nil } }) {
            tree[invalid.key] = nil
        }
        let savedSlides = store.dictionary(forKey: "groupSlides") as? [String: String] ?? [:]
        slides = savedSlides.filter { key, value in
            guard let id = CardID(rawValue: key) else { return false }
            return tree[id]?.contains { $0.rawValue == value } == true
        }
        groups = tree
        order = restored.filter { seen.insert($0).inserted && ($0.kind != .group || tree[$0] != nil) }
        var sizes: [CardID: CardSize] = [:]
        let spans = store.dictionary(forKey: "cardSpans") as? [String: [Int]]
        // Earlier versions saved quarters of the panel and whole rows.
        let scale = spans == nil ? 3 : 1
        for (key, value) in spans ?? store.dictionary(forKey: "cardSizes") as? [String: [Int]] ?? [:] {
            if let card = CardID(rawValue: key), value.count == 2 {
                sizes[card] = CardSize(width: value[0] * scale, height: value[1] * scale)
            }
        }
        self.sizes = sizes
        displayID = store.string(forKey: "displayID")
        onlyWithSecondDisplay = store.object(forKey: "onlyWithSecondDisplay") as? Bool ?? true
        alwaysOnTop = store.bool(forKey: "alwaysOnTop")
    }

    func cards(hasBattery: Bool) -> [CardID] {
        order.filter { parent(of: $0) == nil && visible($0, hasBattery: hasBattery) }
    }

    func visible(_ card: CardID, hasBattery: Bool) -> Bool {
        guard isShown(card), card.kind != .battery || hasBattery else { return false }
        guard let items = groups[card] else { return true }
        return items.contains { visible($0, hasBattery: hasBattery) }
    }

    func removedCards(hasBattery: Bool) -> [CardID] {
        CardKind.baseKinds.map { CardID($0) }.filter { hidden.contains($0.rawValue) && ($0.kind != .battery || hasBattery) }
    }

    func isShown(_ card: CardID) -> Bool { !hidden.contains(card.rawValue) }

    /// Whether the card can appear on the panel: neither it, a containing group nor all of its members are hidden.
    /// An inactive slide counts, since its slider is on the panel.
    func isOnPanel(_ card: CardID) -> Bool {
        var item: CardID? = card
        while let current = item {
            if !isShown(current) { return false }
            item = parent(of: current)
        }
        return hasShownMember(card)
    }

    private func hasShownMember(_ card: CardID) -> Bool {
        groups[card]?.contains { isShown($0) && hasShownMember($0) } ?? true
    }

    private func showMembers(of card: CardID) {
        for child in groups[card] ?? [] {
            hidden.remove(child.rawValue)
            showMembers(of: child)
        }
    }

    func setShown(_ card: CardID, _ shown: Bool) {
        if !shown && card.isCopy {
            order.removeAll { $0 == card }
            sizes[card] = nil
            filters[card.rawValue] = nil
            appearances[card.rawValue] = nil
            styles[card.rawValue] = nil
            claudeSources[card.rawValue] = nil
        } else if shown {
            var item: CardID? = card
            while let current = item {
                hidden.remove(current.rawValue)
                item = parent(of: current)
            }
            // Members removed one by one would leave the group with nothing to show.
            if !hasShownMember(card) { showMembers(of: card) }
        } else { hidden.insert(card.rawValue) }
        if !shown, let selected, !cards(hasBattery: hasBattery).contains(selected) { self.selected = nil }
        onSamplingChange?()
    }

    /// nil gives the width back to the automatic layout.
    func setWidth(_ width: Int?, of card: CardID) {
        sizes[card] = width.map { CardSize(width: $0, height: sizes[card]?.height ?? CardSize.row) }
    }

    /// nil gives the whole size back to the automatic layout.
    func setSize(_ size: CardSize?, of card: CardID) { sizes[card] = size }

    func resetLayout() {
        gridShape = []
        slides = [:]
        groups = [:]
        filters = [:]
        appearances = [:]
        styles = [:]
        claudeSources = [:]
        hidden = []
        order = CardKind.baseKinds.map { CardID($0) }
        sizes = [:]
        selected = nil
        onSamplingChange?()
    }
}
