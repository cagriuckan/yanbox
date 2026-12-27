import XCTest
import YanboxCore
@testable import Yanbox

final class CardTests: XCTestCase {
    @MainActor func testStackGroupAndRestoreGrid() async throws {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let settings = AppSettings(store: store)
        let cpu = CardID(.cpu), memory = CardID(.memory)
        let group = try XCTUnwrap(settings.group(cpu, with: memory))
        for kind in CardKind.baseKinds where ![.cpu, .memory, .disk].contains(kind) {
            settings.setShown(CardID(kind), false)
        }
        let cards = settings.cards(hasBattery: true)
        XCTAssertEqual(cards.count, 2)
        let size = CGSize(width: 820, height: 340)
        let sizes: [CardSize?] = [nil, nil]
        let layout = settings.gridLayout(sizes: sizes, size: size)
        let rects = cards.indices.map { layout.rect($0, width: size.width, height: size.height, spacing: 14) }
        let point = CGPoint(x: rects[1].midX, y: rects[1].maxY - 8)
        let drop = try XCTUnwrap(GridDrop(at: point, source: 0, rects: rects, spacing: 14))
        let plan = try XCTUnwrap(drop.plan(source: 0, sizes: sizes, layout: layout, size: size))
        settings.applyDrop(plan, cards: cards, layout: layout, size: size)
        let restored = AppSettings(store: store)
        XCTAssertEqual(restored.cards(hasBattery: true), cards.reversed())
        XCTAssertEqual(restored.groups[group], [cpu, memory])
        XCTAssertEqual(restored.gridLayout(sizes: sizes, size: size).rows, 6)
        restored.resetLayout()
        XCTAssertEqual(restored.gridLayout(sizes: sizes, size: size), layout)
    }

    @MainActor func testOldSizesAreConverted() throws {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        store.set(["cpu": [2, 1], "disk": [1, 2]], forKey: "cardSizes")
        let settings = AppSettings(store: store)
        XCTAssertEqual(settings.sizes, [CardID(.cpu): CardSize(width: 6, height: 3), CardID(.disk): CardSize(width: 3, height: 6)])
        settings.setSize(CardSize(width: 5, height: 4), of: CardID(.cpu))
        XCTAssertEqual(AppSettings(store: store).sizes, settings.sizes)
    }

    @MainActor func testIndependentCopies() async throws {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        store.set(["network", "claude", "activity"], forKey: "cardOrder")
        store.set(["battery"], forKey: "hiddenCards")
        let original = AppSettings(store: store)
        XCTAssertEqual(original.cards(hasBattery: true).prefix(3).map(\.kind), [.network, .limits, .claude])
        XCTAssertNil(original.duplicate(CardID(.cpu)))
        for base in [CardID(.limits), CardID(.claude)] {
            original.setFilter(.codex, for: base)
            original.setWidth(6, of: base)
            let copy = try XCTUnwrap(original.duplicate(base))
            XCTAssertEqual(original.filter(for: copy), .codex)
            original.setFilter(.claude, for: copy)
            original.setWidth(3, of: copy)
            let cards = original.cards(hasBattery: true)
            let size = CGSize(width: 900, height: 600)
            let sizes = cards.map { original.sizes[$0] }
            let layout = original.gridLayout(sizes: sizes, size: size)
            let rects = cards.indices.map { layout.rect($0, width: size.width, height: size.height, spacing: 14) }
            let source = try XCTUnwrap(cards.firstIndex(of: copy))
            let target = try XCTUnwrap(cards.firstIndex(of: base))
            let point = CGPoint(x: rects[target].minX + 8, y: rects[target].midY)
            let drop = try XCTUnwrap(GridDrop(at: point, source: source, rects: rects, spacing: 14))
            let plan = try XCTUnwrap(drop.plan(source: source, sizes: sizes, layout: layout, size: size))
            original.applyDrop(plan, cards: cards, layout: layout, size: size)
            let restored = AppSettings(store: store)
            let order = restored.cards(hasBattery: true)
            XCTAssertLessThan(try XCTUnwrap(order.firstIndex(of: copy)), try XCTUnwrap(order.firstIndex(of: base)))
            XCTAssertEqual(restored.filter(for: base), .codex)
            XCTAssertEqual(restored.filter(for: copy), .claude)
            XCTAssertEqual(restored.sizes[base]?.width, 6)
            XCTAssertEqual(restored.sizes[copy]?.width, 3)
            XCTAssertFalse(restored.isShown(CardID(.battery)))
            XCTAssertTrue(restored.cards(hasBattery: true).contains(copy))
            original.setShown(copy, false)
            XCTAssertFalse(AppSettings(store: store).cards(hasBattery: true).contains(copy))
        }
        original.resetLayout()
        XCTAssertEqual(original.filter(for: CardID(.limits)), .all)
    }
}

extension CardTests {
    @MainActor func testHiddenSourcesAndCopies() async throws {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let settings = AppSettings(store: store)
        for kind in CardKind.allCases where kind != .clock {
            settings.setShown(CardID(kind), false)
        }
        let model = DashboardModel()
        var demand: [Bool] = []
        model.onClaudeDemand = { demand.append($0) }
        model.githubEnabled = true
        model.start(settings: settings)
        XCTAssertFalse(model.isPolling)
        XCTAssertFalse(model.isSyncingGitHub)
        let github = CardID(.github)
        settings.setShown(github, true)
        XCTAssertTrue(model.isSyncingGitHub)
        XCTAssertFalse(model.isPolling)
        settings.setShown(github, false)
        XCTAssertFalse(model.isSyncingGitHub)
        let limits = CardID(.limits)
        settings.setFilter(.claude, for: limits)
        settings.setShown(limits, true)
        XCTAssertEqual(model.plan.sources, [.claudeLimits])
        let copy = try XCTUnwrap(settings.duplicate(limits))
        settings.setShown(limits, false)
        XCTAssertEqual(demand, [true])
        settings.setFilter(.codex, for: copy)
        XCTAssertEqual(demand, [true, false])
        XCTAssertEqual(model.plan.sources, [.codexLimits])
        let chats = CardID(.claude)
        settings.setFilter(.claude, for: chats)
        settings.setShown(chats, true)
        XCTAssertEqual(model.plan.sources, [.codexLimits, .claudeChats])
        settings.setShown(copy, false)
        settings.setShown(chats, false)
        XCTAssertFalse(model.isPolling)
        settings.setShown(CardID(.clock), false)
        XCTAssertFalse(model.isPolling)
        settings.resetLayout()
        XCTAssertTrue(model.isPolling)
        model.stop()
        XCTAssertFalse(model.isPolling)
        XCTAssertFalse(model.isSyncingGitHub)
        XCTAssertEqual(demand, [true, false, true, false])
    }

    func testOnlyRequestedReadings() async {
        let sampler = Sampler()
        let sample = await sampler.sample([.memory])
        XCTAssertNotNil(sample.memoryUsed)
        XCTAssertNil(sample.processes)
        XCTAssertNil(sample.battery)
        XCTAssertNil(sample.sessions)
        XCTAssertNil(sample.claudeLimits)
        XCTAssertNil(sample.codex)
        XCTAssertNil(sample.disk)
        let rates = await sampler.sample([.cpu, .network])
        XCTAssertNil(rates.cpu)
        XCTAssertNil(rates.down)
        XCTAssertNil(rates.memoryUsed)
        let second = await sampler.sample([.cpu, .network])
        XCTAssertNotNil(second.cpu)
        XCTAssertNotNil(second.down)
    }
}

extension CardTests {
    @MainActor func testLimitStylesAreIndependent() async throws {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let settings = AppSettings(store: store)
        let base = CardID(.limits)
        XCTAssertEqual(settings.limitStyle(for: base), .rings)
        settings.toggleLimitStyle(for: base)
        let copy = try XCTUnwrap(settings.duplicate(base))
        XCTAssertEqual(settings.limitStyle(for: copy), .progress)
        settings.toggleLimitStyle(for: copy)
        settings.setClaudeSource(.terminal, for: copy)
        XCTAssertEqual(AppSettings(store: store).claudeSource(for: copy), .terminal)
        XCTAssertEqual(AppSettings(store: store).claudeSource(for: base), .automatic)
        let restored = AppSettings(store: store)
        XCTAssertEqual(restored.limitStyle(for: base), .progress)
        XCTAssertEqual(restored.limitStyle(for: copy), .rings)
        restored.resetLayout()
        XCTAssertEqual(restored.limitStyle(for: base), .rings)
    }
}

extension CardTests {
    @MainActor func testIndependentCardAppearance() async throws {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let settings = AppSettings(store: store)
        let base = CardID(.claude)
        let style = CardAppearance(name: "Inbox", symbol: "tray.fill", finish: .gradient, tint: 6)
        settings.setAppearance(style, for: base)
        settings.theme = .dusk
        let copy = try XCTUnwrap(settings.duplicate(base))
        XCTAssertEqual(settings.appearance(for: copy), style)
        let photo = CardAppearance(name: "Other", finish: .photo, imagePath: "/tmp/example.png")
        settings.setAppearance(photo, for: copy)
        let loaded = AppSettings(store: store)
        XCTAssertEqual(loaded.theme, .dusk)
        XCTAssertEqual(loaded.appearance(for: base), style)
        XCTAssertEqual(loaded.appearance(for: copy), photo)
        loaded.setShown(copy, false)
        XCTAssertEqual(loaded.appearance(for: copy), CardAppearance())
        loaded.resetLayout()
        XCTAssertEqual(loaded.appearance(for: base).title(base), base.kind.title)
    }
}

extension CardTests {
    func testBarRevealAndTravel() {
        var state = BarVisibility()
        state.update(edge: false, area: true)
        XCTAssertFalse(state.shouldOpen)
        state.update(edge: true, area: true)
        XCTAssertTrue(state.revealed)
        state.update(edge: false, area: true)
        XCTAssertTrue(state.shouldOpen)
        state.update(edge: false, area: false)
        XCTAssertFalse(state.shouldOpen)
    }

    @MainActor func testBarPreference() async {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let settings = AppSettings(store: store)
        XCTAssertTrue(settings.autoHideBar)
        settings.autoHideBar = false
        settings.resetLayout()
        XCTAssertFalse(AppSettings(store: store).autoHideBar)
        settings.autoHideBar = true
        XCTAssertTrue(AppSettings(store: store).autoHideBar)
    }
}

extension CardTests {
    @MainActor func testNestedGroupsAndSampling() async throws {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let settings = AppSettings(store: store)
        let cpu = CardID(.cpu), memory = CardID(.memory), disk = CardID(.disk)
        let network = CardID(.network)
        settings.setWidth(3, of: memory)
        settings.setAppearance(CardAppearance(name: "RAM"), for: memory)
        let inner = try XCTUnwrap(settings.group(memory, with: disk))
        let outer = try XCTUnwrap(settings.group(cpu, with: inner))
        XCTAssertNil(settings.group(outer, with: outer))
        XCTAssertNil(settings.group(inner, with: outer))
        XCTAssertNil(settings.group(outer, with: CardID(.claude)))
        XCTAssertNil(settings.group(outer, with: CardID(.github)))
        XCTAssertEqual(settings.group(outer, with: network), outer)
        settings.moveChild(network, by: -1)
        let saved = AppSettings(store: store)
        XCTAssertEqual(saved.groups[outer], [cpu, network, inner])
        XCTAssertEqual(saved.groups[inner], [memory, disk])
        let roots = saved.cards(hasBattery: true)
        XCTAssertTrue(roots.contains(outer))
        XCTAssertFalse(roots.contains(memory))
        XCTAssertFalse(roots.contains(inner))
        let sources: Set<Source> = [.cpu, .memory, .disk, .network]
        XCTAssertTrue(sources.isSubset(of: saved.samplingPlan.sources))
        saved.setShown(outer, false)
        XCTAssertTrue(sources.isDisjoint(with: saved.samplingPlan.sources))
        saved.setShown(outer, true)
        saved.setShown(inner, false)
        XCTAssertFalse(saved.samplingPlan.sources.contains(.disk))
        saved.setShown(inner, true)
        saved.detach(network)
        XCTAssertTrue(saved.cards(hasBattery: true).contains(network))
        saved.ungroup(inner)
        XCTAssertEqual(saved.groups[outer], [cpu, memory, disk])
        saved.ungroup(outer)
        XCTAssertTrue(saved.groups.isEmpty)
        XCTAssertEqual(saved.sizes[memory]?.width, 3)
        XCTAssertEqual(saved.appearance(for: memory).name, "RAM")
        XCTAssertEqual(AppSettings(store: store).cards(hasBattery: true).count, CardKind.baseKinds.count)
    }
}

extension CardTests {
    @MainActor func testSliderStopsInactiveSourcesAndRestoresNestedSelection() async throws {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let settings = AppSettings(store: store)
        for kind in CardKind.baseKinds where ![.clock, .memory, .network].contains(kind) {
            settings.setShown(CardID(kind), false)
        }
        let memory = CardID(.memory), network = CardID(.network), clock = CardID(.clock)
        let inner = try XCTUnwrap(settings.group(memory, with: network, slider: true))
        let outer = try XCTUnwrap(settings.group(clock, with: inner, slider: true))
        let model = DashboardModel()
        model.start(settings: settings)
        defer { model.stop() }
        XCTAssertFalse(model.isPolling)
        settings.stepSlide(in: outer, by: -1)
        XCTAssertEqual(model.plan.sources, [.memory])
        settings.stepSlide(in: inner, by: 1)
        XCTAssertEqual(model.plan.sources, [.network])
        settings.moveChild(network, by: -1)
        let saved = AppSettings(store: store)
        XCTAssertEqual(saved.visibleChildren(outer), [inner])
        XCTAssertEqual(saved.visibleChildren(inner), [network])
        XCTAssertEqual(saved.samplingPlan.sources, [.network])
        settings.setShown(network, false)
        XCTAssertEqual(model.plan.sources, [.memory])
        settings.setShown(network, true)
        settings.setSlider(false, for: inner)
        XCTAssertEqual(model.plan.sources, [.memory, .network])
        settings.stepSlide(in: outer, by: 1)
        XCTAssertFalse(model.isPolling)
        settings.setSlider(false, for: outer)
        XCTAssertEqual(model.plan.sources, [.memory, .network])
        settings.setShown(outer, false)
        XCTAssertFalse(model.isPolling)
    }

    @MainActor func testSliderBatteryFallbackAndRemoval() async throws {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let settings = AppSettings(store: store)
        let cpu = CardID(.cpu), battery = CardID(.battery), disk = CardID(.disk)
        let group = try XCTUnwrap(settings.group(cpu, with: battery))
        settings.group(group, with: disk)
        settings.setSlider(true, for: group)
        XCTAssertFalse(settings.samplingPlan.sources.contains(.battery))
        settings.selectSlide(battery, in: group)
        XCTAssertTrue(settings.samplingPlan.sources.contains(.battery))
        settings.hasBattery = false
        XCTAssertEqual(settings.visibleChildren(group), [cpu])
        XCTAssertFalse(settings.samplingPlan.sources.contains(.battery))
        settings.selectSlide(disk, in: group)
        settings.detach(disk)
        XCTAssertEqual(settings.visibleChildren(group), [cpu])
        XCTAssertTrue(AppSettings(store: store).isSlider(group))
        settings.ungroup(group)
        XCTAssertFalse(settings.isSlider(group))
    }
}

extension CardTests {
    @MainActor private func withSettings(_ body: (AppSettings) throws -> Void) rethrows {
        let suite = UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        try body(AppSettings(store: store))
    }

    @MainActor func testHiddenGroupsCanBeShownAgain() async throws {
        try withSettings { settings in
            let memory = CardID(.memory), disk = CardID(.disk), cpu = CardID(.cpu)
            let inner = try XCTUnwrap(settings.group(memory, with: disk))
            let outer = try XCTUnwrap(settings.group(cpu, with: inner))
            settings.customize(outer)
            for card in [memory, disk, cpu] { settings.setShown(card, false) }
            XCTAssertFalse(settings.cards(hasBattery: true).contains(outer))
            XCTAssertFalse(settings.isOnPanel(outer))
            XCTAssertNil(settings.selected, "A group that left the panel stays selected")
            settings.setShown(outer, true)
            XCTAssertTrue(settings.cards(hasBattery: true).contains(outer))
            XCTAssertEqual(settings.visibleChildren(inner), [memory, disk])

            // Members of a hidden group are off the panel, and showing one brings the group back.
            settings.setShown(outer, false)
            XCTAssertFalse(settings.isOnPanel(memory))
            settings.setShown(memory, true)
            XCTAssertTrue(settings.isOnPanel(memory))
            XCTAssertTrue(settings.isOnPanel(outer))
        }
    }

    @MainActor func testDetachMovesUpOneLevel() async throws {
        try withSettings { settings in
            let memory = CardID(.memory), disk = CardID(.disk), battery = CardID(.battery), cpu = CardID(.cpu)
            var inner = try XCTUnwrap(settings.group(memory, with: disk))
            inner = try XCTUnwrap(settings.group(inner, with: battery))
            let outer = try XCTUnwrap(settings.group(cpu, with: inner))
            settings.detach(battery)
            XCTAssertEqual(settings.groups[outer], [cpu, inner, battery])
            settings.detach(disk)
            XCTAssertEqual(settings.groups[outer], [cpu, memory, disk, battery])
            settings.detach(cpu)
            XCTAssertNil(settings.parent(of: cpu))
        }
    }

    @MainActor func testMoveStepsOverHiddenMembersAndSlidesKeepDirection() async throws {
        try withSettings { settings in
            let memory = CardID(.memory), disk = CardID(.disk), cpu = CardID(.cpu)
            var group = try XCTUnwrap(settings.group(cpu, with: memory, slider: true))
            group = try XCTUnwrap(settings.group(group, with: disk))
            settings.setShown(memory, false)
            settings.moveChild(cpu, by: 1)
            XCTAssertEqual(settings.visibleChildren(group), [cpu])
            XCTAssertEqual(settings.availableChildren(group), [disk, cpu])
            settings.setShown(memory, true)
            settings.selectSlide(disk, in: group)
            settings.stepSlide(in: group, by: -1)
            XCTAssertEqual(settings.slideDirections[group], -1)
            settings.stepSlide(in: group, by: 1)
            XCTAssertEqual(settings.visibleChildren(group), [disk])
            XCTAssertEqual(settings.slideDirections[group], 1)
        }
    }
}
