import SwiftUI
import YanboxCore

struct DashboardView: View {
    let model: DashboardModel
    let settings: AppSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        CardGrid(model: model, settings: settings)
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, settings.autoHideBar && !settings.isEditing ? 18 : 74)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { DashboardBar(settings: settings) }
        .background {
            // Clicking outside the cards leaves Customize.
            Backdrop(theme: settings.theme)
                .contentShape(Rectangle())
                .onTapGesture { settings.isEditing = false }
        }
        .environment(\.colorScheme, .dark)
        .environment(\.locale, appLocale)
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: settings.isEditing)
    }
}

struct CardGrid: View {
    private struct Drag {
        let card: CardID
        let cards: [CardID]
        var offset = CGSize.zero
        /// The arrangement on screen. nil until the other cards make room.
        var plan: GridDrop.Plan?
        /// The card and side under the pointer, as positions in the arrangement on screen.
        var drop: GridDrop?
        /// Where the cards go next if the pointer stays on this side or lets go.
        var next: GridDrop.Plan?
    }

    static let spacing = 14.0
    let model: DashboardModel
    let settings: AppSettings
    private struct Resize {
        let card: CardID
        /// The card's size on screen when the drag began, and the size of one grid step then.
        let start: CardSize
        let step: CGSize
        let frame: CGSize
        var size: CardSize
    }

    /// The line between cards being moved, and the layout it started from.
    private struct Line {
        let card: CardID
        let edge: BentoLayout.Edge
        let cards: [CardID]
        let start: BentoLayout
        var layout: BentoLayout
    }

    @State private var line: Line?
    @State private var drag: Drag?
    @State private var resize: Resize?
    @State private var dwell: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let cards = settings.cards(hasBattery: settings.hasBattery)
        GeometryReader { geo in
            let sizes = cards.map { card in
                resize.flatMap { $0.card == card && $0.size != $0.start ? $0.size : nil } ?? settings.sizes[card]
            }
            let layout = line.flatMap { $0.cards == cards ? $0.layout : nil } ?? settings.gridLayout(sizes: sizes, size: geo.size)
            let base = cards.indices.map { layout.rect($0, width: geo.size.width, height: geo.size.height, spacing: Self.spacing) }
            let live = drag?.cards == cards ? drag : nil
            let rects = shownRects(base, plan: live?.plan, size: geo.size)
            ZStack(alignment: .topLeading) {
                ForEach(Array(cards.enumerated()), id: \.element) { i, card in
                    let dragged = live?.card == card
                    let rect = dragged ? base[i] : rects[i]
                    CardView(card: card, model: model, settings: settings)
                        .overlay { if settings.isEditing { EditOverlay(card: card, settings: settings,
                                                                                isTarget: live.map { $0.drop?.side == .onto && target($0) == i } ?? false,
                                                                                resizing: resize?.card == card || line?.card == card ? share(layout.cells[i], rows: layout.rows) : nil,
                                                                                resizeGesture: resizeGesture(card, frame: rect.size, rows: layout.rows, size: geo.size)) } }
                        .overlay {
                            // While customizing, a right-click opens the card's menu instead.
                            if !settings.isEditing && !CommandLine.arguments.contains("--snapshot") {
                                SecondaryClick { settings.customize(card) }
                            }
                        }
                        .frame(width: rect.width, height: rect.height)
                        .contentShape(Rectangle())
                        .scaleEffect(dragged ? 0.96 : 1)
                        .opacity(dragged ? 0.5 : 1)
                        .offset(x: rect.minX + (live.map { dragged ? $0.offset.width : 0 } ?? 0),
                                y: rect.minY + (live.map { dragged ? $0.offset.height : 0 } ?? 0))
                        .zIndex(dragged ? 1 : 0)
                        .onTapGesture { if settings.isEditing { settings.selected = card } }
                        // Simultaneous, so a slide's own swipe does not hold it back.
                        .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in settings.customize(card) },
                                             including: settings.isEditing ? .subviews : .all)
                        .accessibilityAction(named: L("Customize", "Özelleştir")) { settings.customize(card) }
                        .gesture(dragGesture(i, cards: cards, base: base, sizes: sizes, layout: layout, size: geo.size), including: settings.isEditing ? .all : .subviews)
                        .animation(reduceMotion || dragged ? nil : .snappy(duration: 0.3), value: rect)
                }
                if settings.isEditing && live == nil {
                    ForEach(Array(cards.enumerated()), id: \.element) { i, card in
                        lineHandle(.right, i, cards: cards, layout: layout, rect: rects[i], size: geo.size)
                        lineHandle(.bottom, i, cards: cards, layout: layout, rect: rects[i], size: geo.size)
                    }
                }
                if let live, let source = cards.firstIndex(of: live.card) {
                    // The slot the card falls into when released.
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(.mint.opacity(0.8), style: StrokeStyle(lineWidth: 2, dash: [9, 5]))
                        .frame(width: rects[source].width, height: rects[source].height)
                        .offset(x: rects[source].minX, y: rects[source].minY)
                        .allowsHitTesting(false)
                    if let i = target(live), live.drop?.side == .onto {
                        dropGuide(card: live.card, onto: cards[i])
                            .frame(width: rects[i].width, height: rects[i].height)
                            .offset(x: rects[i].minX, y: rects[i].minY)
                            .allowsHitTesting(false).zIndex(2)
                    }
                }
                if cards.isEmpty {
                    Text(L("Choose Cards below to add a card.", "Aşağıdaki Kartlar düğmesinden kart ekleyebilirsin."))
                        .font(.system(size: 20)).foregroundStyle(.white.opacity(0.7))
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .coordinateSpace(name: "grid")
        }
    }

    /// The card's share of the panel, shown while resizing.
    private func share(_ cell: GridCell, rows: Int) -> String {
        "\(Int((Double(cell.w) / Double(BentoLayout.columns) * 100).rounded())) × \(Int((Double(cell.h) / Double(max(1, rows)) * 100).rounded()))%"
    }

    /// A grip in the gap after a card. Dragging it resizes the cards on both sides.
    @ViewBuilder private func lineHandle(_ edge: BentoLayout.Edge, _ i: Int, cards: [CardID], layout: BentoLayout,
                                         rect: CGRect, size: CGSize) -> some View {
        let cell = layout.cells[i], across = edge == .right
        if across ? cell.x + cell.w < BentoLayout.columns : cell.y + cell.h < layout.rows {
            let active = line?.card == cards[i] && line?.edge == edge
            Capsule().fill(active ? Color.green : .white.opacity(0.55))
                .frame(width: across ? 5 : 44, height: across ? 44 : 5)
                .frame(width: across ? Self.spacing + 6 : rect.width, height: across ? rect.height : Self.spacing + 6)
                .contentShape(Rectangle())
                .modifier(ResizePointer(edge: edge))
                .gesture(lineGesture(edge, i, cards: cards, layout: layout, size: size))
                .help(L("Drag to resize the cards on both sides", "İki yandaki kartları boyutlandırmak için sürükle"))
                .accessibilityHidden(true)
                .offset(x: across ? rect.maxX - 3 : rect.minX, y: across ? rect.minY : rect.maxY - 3)
        }
    }

    private func lineGesture(_ edge: BentoLayout.Edge, _ i: Int, cards: [CardID], layout: BentoLayout, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("grid"))
            .onChanged { g in
                var state = line?.cards == cards ? line! : Line(card: cards[i], edge: edge, cards: cards, start: layout, layout: layout)
                let step = edge == .right ? (size.width + Self.spacing) / CGFloat(BentoLayout.columns)
                    : (size.height + Self.spacing) / CGFloat(max(1, state.start.rows))
                let distance = edge == .right ? g.translation.width : g.translation.height
                guard let index = cards.firstIndex(of: state.card),
                      let moved = state.start.moving(state.edge, of: index, by: Int((distance / step).rounded()),
                                                     portrait: size.width < size.height) else { return }
                state.layout = moved
                settings.selected = state.card
                line = state
            }
            .onEnded { _ in
                if let line, line.cards == cards { settings.applyMove(line.layout, from: line.start, cards: cards, size: size) }
                line = nil
            }
    }

    /// Dragging the corner snaps to the grid's small steps. The other cards flow around the new size.
    private func resizeGesture(_ card: CardID, frame: CGSize, rows: Int, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("grid"))
            .onChanged { g in
                settings.selected = card
                var state: Resize
                if let resize, resize.card == card {
                    state = resize
                } else {
                    let step = CGSize(width: (size.width + Self.spacing) / CGFloat(BentoLayout.columns),
                                      height: (size.height + Self.spacing) / CGFloat(max(1, rows)))
                    let start = Self.gridSize(frame, step: step)
                    state = Resize(card: card, start: start, step: step, frame: frame, size: start)
                }
                state.size = Self.gridSize(CGSize(width: state.frame.width + g.translation.width,
                                                  height: state.frame.height + g.translation.height), step: state.step)
                // Moving the pointer sideways a little should not change the height, and the reverse.
                if abs(g.translation.width) < state.step.width / 2 { state.size.width = state.start.width }
                if abs(g.translation.height) < state.step.height / 2 { state.size.height = state.start.height }
                resize = state
            }
            .onEnded { _ in
                if let resize, resize.card == card, resize.size != resize.start { settings.setSize(resize.size, of: card) }
                resize = nil
            }
    }

    private static func gridSize(_ frame: CGSize, step: CGSize) -> CardSize {
        CardSize(width: Int(((frame.width + spacing) / step.width).rounded()),
                 height: Int(((frame.height + spacing) / step.height).rounded()))
    }

    /// Each card's rectangle while the others make room, in the original card order.
    private func shownRects(_ base: [CGRect], plan: GridDrop.Plan?, size: CGSize) -> [CGRect] {
        guard let plan, plan.order.count == base.count else { return base }
        var rects = base
        for (position, card) in plan.order.enumerated() {
            rects[card] = plan.layout.rect(position, width: size.width, height: size.height, spacing: Self.spacing)
        }
        return rects
    }

    private func target(_ drag: Drag) -> Int? {
        drag.drop.map { drag.plan?.order[$0.target] ?? $0.target }
    }

    private func dropGuide(card: CardID, onto other: CardID) -> some View {
        let valid = card.kind.canGroup && other.kind.canGroup
        let text = !valid ? L("Can’t group", "Gruplanamaz")
            : other.kind == .group ? L("Add to group", "Gruba ekle") : L("Group", "Grupla")
        let color: Color = valid ? .mint : .orange
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return shape.fill(color.opacity(0.2))
            .overlay(shape.strokeBorder(color, style: StrokeStyle(lineWidth: 3, dash: [9, 5])))
            .overlay {
                Label(text, systemImage: valid ? "square.stack.3d.up" : "nosign")
                    .font(.headline).padding(10).background(color, in: Capsule()).foregroundStyle(.black)
            }
    }

    private func dragGesture(_ source: Int, cards: [CardID], base: [CGRect], sizes: [CardSize?],
                             layout: BentoLayout, size: CGSize) -> some Gesture {
        func track(_ g: DragGesture.Value) {
            var state = drag?.cards == cards ? drag! : Drag(card: cards[source], cards: cards)
            state.offset = g.translation
            defer { drag = state }
            // Work in positions of the arrangement on screen, which may already have made room.
            let order = state.plan?.order ?? Array(cards.indices)
            let rects = shownRects(base, plan: state.plan, size: size)
            let position = order.firstIndex(of: source) ?? source
            let drop = GridDrop(at: g.location, source: position, rects: order.map { rects[$0] }, spacing: Self.spacing)
            guard drop != state.drop else { return }
            dwell?.cancel()
            state.drop = drop
            state.next = nil
            // nil over the middle of a card, which groups instead.
            guard let plan = drop?.plan(source: position, sizes: order.map { sizes[$0] },
                                        layout: state.plan?.layout ?? layout, size: size)?.following(state.plan) else { return }
            state.next = plan
            // Make room only when the pointer rests, so cards hold still on the way to another one.
            dwell = Task {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, drag?.cards == cards, let next = drag?.next else { return }
                drag?.plan = next
                drag?.next = nil
                drag?.drop = nil
            }
        }
        return DragGesture(minimumDistance: 8, coordinateSpace: .named("grid"))
            .onChanged { g in
                settings.selected = cards[source]
                track(g)
            }
            .onEnded { g in
                track(g)
                dwell?.cancel()
                guard let end = drag else { return }
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) {
                    drag = nil
                    if end.drop?.side == .onto {
                        // A drop onto a card never reorders. The group takes the place of the card below.
                        if let i = target(end) { settings.group(cards[i], with: cards[source]) }
                    } else if let plan = end.next ?? end.plan {
                        settings.applyDrop(plan, cards: cards, layout: layout, size: size)
                    }
                }
            }
    }
}

/// Catches a right-click or Control-click and lets every other event through.
private struct SecondaryClick: NSViewRepresentable {
    let action: () -> Void

    final class Catcher: NSView {
        var action: () -> Void = {}
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let secondary = event.type == .rightMouseDown || event.type == .rightMouseUp ||
                (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            return secondary ? super.hitTest(point) : nil
        }
        override func rightMouseDown(with event: NSEvent) { action() }
        override func mouseDown(with event: NSEvent) { action() }
    }

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.action = action }
}

private struct EditOverlay<Resizing: Gesture>: View {
    let card: CardID
    let settings: AppSettings
    let isTarget: Bool
    /// The card's share of the panel while it is being resized.
    let resizing: String?
    let resizeGesture: Resizing

    var body: some View {
        let selected = settings.selected == card
        let border = isTarget ? Color.cyan : selected ? .green : .white.opacity(0.2)
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(border, lineWidth: isTarget || selected ? 3 : 1)
            .contentShape(Rectangle())
            .modifier(CardMenu(card: card, settings: settings))
            // A group keeps its slide controls and its members' menus while editing.
            .allowsHitTesting(card.kind != .group)
            .overlay(alignment: .topTrailing) {
                Button { settings.setShown(card, false) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(Color(white: 0.28), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(L("Remove", "Kaldır"))
                .accessibilityLabel(L("Remove \(card.title)", "\(card.title) kartını kaldır"))
                .padding(10)
            }
            .overlay(alignment: .topTrailing) {
                if card.kind.filterable {
                    ProviderControls(card: card, settings: settings).padding(.trailing, 52).padding(.top, 15)
                }
            }
            .overlay(alignment: .bottomTrailing) { corner(selected: selected) }
            .overlay {
                if let resizing {
                    Text(resizing).monospacedDigit()
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(.mint, in: Capsule()).foregroundStyle(.black)
                        .allowsHitTesting(false)
                }
            }
            .foregroundStyle(.white)
    }

    private func corner(selected: Bool) -> some View {
        Path { p in
            p.move(to: CGPoint(x: 37, y: 14))
            p.addLine(to: CGPoint(x: 37, y: 20))
            p.addArc(center: CGPoint(x: 20, y: 20), radius: 17, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
            p.addLine(to: CGPoint(x: 14, y: 37))
        }
        .stroke(selected || resizing != nil ? Color.green : .white.opacity(0.75), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        .frame(width: 40, height: 40)
        .contentShape(Rectangle())
        .modifier(ResizePointer())
        .gesture(resizeGesture)
        .simultaneousGesture(TapGesture(count: 2).onEnded { settings.setSize(nil, of: card) })
        .help(L("Drag to resize. Double-click for automatic size.", "Boyutlandırmak için sürükle. Otomatik boyut için çift tıkla."))
        .accessibilityElement()
        .accessibilityLabel(L("Width of \(card.title)", "\(card.title) genişliği"))
        .accessibilityValue(settings.sizes[card].map { "\($0.width)/\(BentoLayout.columns)" } ?? L("Automatic", "Otomatik"))
        .accessibilityAdjustableAction { direction in
            let size = settings.sizes[card] ?? CardSize(width: 3, height: CardSize.row)
            settings.setSize(CardSize(width: size.width + (direction == .increment ? 1 : -1), height: size.height), of: card)
        }
    }
}

private struct ResizePointer: ViewModifier {
    /// nil for the corner.
    var edge: BentoLayout.Edge?

    func body(content: Content) -> some View {
        if #available(macOS 15, *) { content.pointerStyle(.frameResize(position: edge == .right ? .trailing : edge == .bottom ? .bottom : .bottomTrailing)) } else { content }
    }
}

private struct CardMenu: ViewModifier {
    let card: CardID
    let settings: AppSettings

    func body(content: Content) -> some View {
        content.contextMenu {
            Button(L("Card appearance…", "Kart görünümü…")) { StyleWindow.show(card, settings: settings) }
            if settings.sizes[card] != nil && settings.parent(of: card) == nil {
                Button(L("Automatic size", "Otomatik boyut")) { settings.setSize(nil, of: card) }
            }
            if card.kind.canGroup {
                GroupActions(card: card, settings: settings)
            }
            if card.kind.filterable {
                Button(L("Duplicate", "Çoğalt")) { settings.duplicate(card) }
            }
            Button(L("Remove", "Kaldır")) { settings.setShown(card, false) }
        }
    }
}

struct CardView: View {
    let card: CardID
    let model: DashboardModel
    let settings: AppSettings
    var nested = false
    var compact = false
    private var kind: CardKind { card.kind }
    private var filter: ProviderFilter { settings.filter(for: card) }
    // CPU load needs two samples, so a newly opened slide has no reading for a second.
    private var cpuText: String { model.cpuHistory.isEmpty ? "–" : percent(model.cpu) }

    var body: some View {
        let appearance = settings.appearance(for: card)
        VStack(alignment: .leading, spacing: nested ? 5 : kind.filterable ? 7 : 12) {
            HStack(spacing: 4) {
                Group {
                    if kind == .github && appearance.symbol.isEmpty {
                        ProviderLogo(name: "GitHub")
                    } else {
                        Image(systemName: appearance.symbol.isEmpty ? kind.symbol : appearance.symbol)
                            .foregroundStyle(appearance.color ?? .white.opacity(0.8))
                    }
                    ViewThatFits(in: .horizontal) {
                        Text(appearance.title(card)).fixedSize()
                        Text(kind == .limits && appearance.name.isEmpty ? L("AI limits", "AI limitleri") : appearance.title(card))
                    }.help(appearance.title(card))
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1).minimumScaleFactor(0.75)
                if kind == .group && settings.isSlider(card) {
                    Spacer(minLength: 0)
                    SlideControls(group: card, settings: settings)
                        .padding(.trailing, settings.isEditing && !nested ? 36 : 0)
                } else if kind.filterable && settings.isEditing {
                    Spacer(minLength: 0)
                    ProviderControls(card: card, settings: settings)
                        .hidden().padding(.trailing, 37)
                } else if kind.filterable {
                    Spacer(minLength: 0)
                    ProviderControls(card: card, settings: settings)
                }
            }
            VStack(alignment: .leading, spacing: compact ? 4 : 8) {
                if compact { smallContent } else { content }
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(nested ? 10 : kind == .group ? 12 : kind.filterable ? 15 : 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GlassSurface(shape: RoundedRectangle(cornerRadius: nested ? 12 : 20, style: .continuous), appearance: appearance))
        // The surface ignores the pointer, so empty space needs its own shape for the menu.
        .contentShape(Rectangle())
        .modifier(CardMenu(card: card, settings: settings))
        .foregroundStyle(.white)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var smallContent: some View {
        switch kind {
        case .cpu:
            BigText(cpuText, size: 29)
            Sparkline(values: model.cpuHistory, ceiling: 1, color: .green)
        case .clock:
            TimelineView(.everyMinute) { time in
                BigText(time.date.formatted(date: .omitted, time: .shortened), size: 32)
            }
        case .memory, .disk, .battery:
            let value = kind == .disk ? ratio(Double(model.disk.used), Double(model.disk.total)) :
                kind == .memory ? ratio(Double(model.memoryUsed), Double(model.memoryTotal)) :
                Double(model.battery?.percent ?? 0) / 100
            BigText(percent(value), size: 29)
            Spacer(minLength: 0)
            Bar(value: value, warnsWhenHigh: kind != .battery)
        case .network:
            VStack(alignment: .leading, spacing: 2) {
                RateRow(symbol: "arrow.down", rate: model.down, color: .cyan, size: 17)
                RateRow(symbol: "arrow.up", rate: model.up, color: .orange, size: 17)
            }
            Sparkline(values: model.downHistory, ceiling: max(100_000, model.downHistory.max() ?? 0), color: .cyan)
        case .processes:
            FittingRows(model.processes, height: 20) { process in
                HStack {
                    Text(process.name).lineLimit(1)
                    Spacer()
                    Text(percent(process.cpu / 100)).monospacedDigit()
                }.font(.caption)
            }
        default: content
        }
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .group:
            NestedGrid(group: card, model: model, settings: settings)
        case .clock:
            TimelineView(.everyMinute) { t in
                VStack(alignment: .leading, spacing: 4) {
                    BigText(t.date.formatted(date: .omitted, time: .shortened), size: 96)
                    Text(t.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(appLocale)))
                        .font(.system(size: 20)).foregroundStyle(.white.opacity(0.7))
                }
            }
        case .cpu:
            BigText(cpuText)
            Sparkline(values: model.cpuHistory, ceiling: 1, color: .green)
        case .memory:
            BigText(percent(ratio(Double(model.memoryUsed), Double(model.memoryTotal))))
            Detail("\(bytes(Int64(model.memoryUsed), .memory)) / \(bytes(Int64(model.memoryTotal), .memory))")
            Spacer(minLength: 0)
            Bar(value: ratio(Double(model.memoryUsed), Double(model.memoryTotal)))
        case .network:
            VStack(alignment: .leading, spacing: 4) {
                RateRow(symbol: "arrow.down", rate: model.down, color: .cyan)
                RateRow(symbol: "arrow.up", rate: model.up, color: .orange)
            }
            Sparkline(values: model.downHistory, ceiling: max(100_000, model.downHistory.max() ?? 0), color: .cyan)
        case .claude:
            let chats = model.sessions.filter { filter.includes($0.tool) }
            ChatList(chats: chats, combined: filter == .all)
        case .limits:
            LimitView(model: model, filter: filter, style: settings.limitStyle(for: card), source: settings.claudeSource(for: card))
        case .github:
            if let error = model.githubError {
                Detail(error)
            } else if let queue = model.reviews {
                HStack(alignment: .firstTextBaseline) {
                    BigText(String(queue.issueCount), size: 48)
                    Text(L("review requests", "inceleme isteği")).foregroundStyle(.secondary).font(.title3)
                }
                FittingRows(queue.nodes) { review in ReviewRow(review: review, demo: model.demoMode) }
                if let date = model.synced { Updated(date: date) }
            } else if model.githubEnabled {
                Detail(L("Syncing…", "Eşitleniyor…"))
            } else {
                Label(L("Sync off", "Eşitleme kapalı"), systemImage: "pause.circle").font(.title2)
                Text(L("Enable Sync GitHub via gh in the menu bar.", "Menü çubuğundan “GitHub’ı gh ile eşitle” seçeneğini aç."))
                    .font(.body).foregroundStyle(.secondary)
            }
        case .processes:
            FittingRows(model.processes) { p in
                HStack {
                    Text(p.name).lineLimit(1)
                    Spacer()
                    Text(percent(p.cpu / 100)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
                }
                .font(.system(size: 20))
            }
        case .disk:
            let used = ratio(Double(model.disk.used), Double(model.disk.total))
            BigText(percent(used))
            Detail(L("\(bytes(model.disk.total - model.disk.used, .file)) free",
                     "\(bytes(model.disk.total - model.disk.used, .file)) boş"))
            Spacer(minLength: 0)
            Bar(value: used)
        case .battery:
            if let b = model.battery {
                BigText(percent(Double(b.percent) / 100))
                Detail(b.isCharging ? L("Charging", "Şarj oluyor") : b.onAC ? L("Plugged in", "Prize takılı") : L("On battery", "Pilden çalışıyor"))
                Spacer(minLength: 0)
                Bar(value: Double(b.percent) / 100, warnsWhenHigh: false)
            }
        }
    }
}

private func ratio(_ a: Double, _ b: Double) -> Double { b > 0 ? a / b : 0 }
private func percent(_ v: Double) -> String { v.formatted(.percent.precision(.fractionLength(0)).locale(appLocale)) }
private func bytes(_ v: Int64, _ style: ByteCountFormatStyle.Style) -> String { v.formatted(.byteCount(style: style).locale(appLocale)) }

private struct BigText: View {
    let text: String
    let size: CGFloat
    init(_ text: String, size: CGFloat = 72) { self.text = text; self.size = size }
    var body: some View {
        Text(text).font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.4)
    }
}

private struct Detail: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: 20)).foregroundStyle(.white.opacity(0.7)) }
}

/// Shows as many rows as the card has room for.
private struct FittingRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let height: CGFloat
    let row: (Item) -> Row
    init(_ items: [Item], height: CGFloat = 36, @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.height = height
        self.row = row
    }
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                ForEach(items.prefix(max(1, Int(geo.size.height / height)))) { row($0).frame(height: height) }
            }
        }
    }
}

private struct RateRow: View {
    let symbol: String
    let rate: Double
    let color: Color
    var size: CGFloat = 26
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(bytes(Int64(rate), .file) + L("/s", "/sn")).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
        }
        .font(.system(size: size, weight: .semibold, design: .rounded))
    }
}

private struct Updated: View {
    let date: Date
    var body: some View {
        HStack {
            Image(systemName: "arrow.triangle.2.circlepath")
            Text(L("Updated ", "Güncellendi ") + date.formatted(date: .omitted, time: .shortened))
        }.font(.caption).foregroundStyle(.secondary)
    }
}

private struct ChatList: View {
    let chats: [ClaudeSession]
    let combined: Bool

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 490
            let minHeight: CGFloat = wide ? 38 : 48
            let count = max(1, min(chats.count, Int(geo.size.height / minHeight)))
            let rowHeight = min(wide ? 58 : 78, geo.size.height / CGFloat(count))
            if chats.isEmpty {
                Label(L("No chats in the last 12 hours", "Son 12 saatte sohbet yok"), systemImage: "bubble.left")
                    .foregroundStyle(.secondary).font(.callout)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if CommandLine.arguments.contains("--snapshot") {
                rows(Array(chats.prefix(count)), width: geo.size.width, height: rowHeight)
            } else {
                ScrollView {
                    rows(chats, width: geo.size.width, height: rowHeight)
                }.scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private func rows(_ items: [ClaudeSession], width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { chat in
                SessionRow(session: chat, width: width, height: height, combined: combined)
                    .frame(height: height)
                    .overlay(alignment: .bottom) {
                        if chat.id != chats.last?.id {
                            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
                        }
                    }
            }
        }
    }
}

private struct SessionRow: View {
    let session: ClaudeSession
    let width: CGFloat
    let height: CGFloat
    let combined: Bool

    var body: some View {
        let style = status
        let wide = width >= 490
        let spacious = height >= 68
        let title = Text(session.title).font(.system(size: spacious ? 17 : 15, weight: .medium))
            .lineLimit(spacious ? 2 : 1).help(session.title)
        let badge = HStack(spacing: 4) {
            Image(systemName: style.0)
            Text(style.2)
        }.font(.system(size: 12, weight: .medium)).foregroundStyle(style.1)
            .lineLimit(1).minimumScaleFactor(0.8)
        let age = TimelineView(.everyMinute) { time in
            Text(shortInterval(time.date.timeIntervalSince(session.lastActivity)))
                .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
        }
        return HStack(spacing: 10) {
            ProviderLogo(name: session.tool, size: spacious ? 26 : 21)
                .help(session.tool)
            if wide {
                title
                Spacer(minLength: 0)
                badge.fixedSize()
                age.frame(width: 65, alignment: .trailing)
            } else {
                VStack(alignment: .leading, spacing: spacious ? 5 : 3) {
                    title
                    HStack(spacing: 6) {
                        if combined && width >= 290 {
                            Text(session.tool).font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        badge
                        Spacer(minLength: 0)
                        age
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var status: (String, Color, String) {
        switch session.state {
        case .question: ("questionmark.bubble.fill", .orange, L("Waiting for you", "Yanıt bekliyor"))
        case .failed: ("exclamationmark.triangle.fill", .red, L("Error", "Hata"))
        case .waiting: ("bubble.left.fill", .cyan, L("AI replied", "AI cevapladı"))
        case .working: ("waveform", .mint, L("Working", "Çalışıyor"))
        case .cancelled: ("stop.circle", .gray, L("Stopped", "Durduruldu"))
        case .unknown: ("questionmark.circle", .gray, L("Unknown", "Bilinmiyor"))
        case .idle: ("checkmark", .gray, L("Completed", "Tamamlandı"))
        }
    }
}

private struct ReviewRow: View {
    let review: Review
    let demo: Bool
    var body: some View {
        let style = status
        Button {
            if !demo && review.url.host == "github.com" && review.url.scheme == "https" {
                NSWorkspace.shared.open(review.url)
            }
        } label: {
            HStack {
                Text("\(review.repository.name) #\(review.number)").fontWeight(.medium)
                Spacer()
                Label(style.1, systemImage: style.0).foregroundStyle(style.2)
            }.font(.system(size: 14)).lineLimit(1).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var status: (String, String, Color) {
        switch review.checks {
        case "SUCCESS": ("checkmark.circle.fill", L("Passed", "Geçti"), .mint)
        case "FAILURE", "ERROR": ("xmark.circle.fill", L("Failed", "Başarısız"), .red)
        case "PENDING", "EXPECTED": ("clock", L("Pending", "Bekliyor"), .orange)
        default: ("minus.circle", L("No checks", "Kontrol yok"), .gray)
        }
    }
}

private struct Bar: View {
    let value: Double
    var warnsWhenHigh = true
    var body: some View {
        let bad = warnsWhenHigh ? value > 0.9 : value < 0.2
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule().fill(bad ? Color.orange : .green).frame(width: geo.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 10)
    }
}

private struct Sparkline: View {
    let values: [Double]
    let ceiling: Double
    let color: Color
    var body: some View {
        GeometryReader { geo in
            let line = path(in: geo.size)
            ZStack {
                if values.count > 1 {
                    Path { p in
                        p.addPath(line)
                        p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                        p.addLine(to: CGPoint(x: x(0, geo.size), y: geo.size.height))
                        p.closeSubpath()
                    }
                    .fill(color.opacity(0.15))
                }
                line.stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
    // The newest value sits at the right edge, so a short history grows from the right.
    private func x(_ i: Int, _ size: CGSize) -> CGFloat {
        size.width * (1 - CGFloat(values.count - 1 - i) / CGFloat(DashboardModel.historyLength - 1))
    }
    private func path(in size: CGSize) -> Path {
        Path { p in
            guard values.count > 1, ceiling > 0 else { return }
            for (i, v) in values.enumerated() {
                let pt = CGPoint(x: x(i, size), y: size.height * (1 - CGFloat(min(max(v / ceiling, 0), 1))))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
    }
}
