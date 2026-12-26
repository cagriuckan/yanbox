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
        .background(Backdrop(theme: settings.theme))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, appLocale)
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: settings.isEditing)
    }
}

struct CardGrid: View {
    static let spacing = 14.0
    let model: DashboardModel
    let settings: AppSettings
    @State private var drag: (card: CardID, offset: CGSize, cards: [CardID], drop: GridDrop?, plan: GridDrop.Plan?)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let cards = settings.cards(hasBattery: settings.hasBattery)
        GeometryReader { geo in
            let sizes = cards.map { settings.sizes[$0] }
            let layout = settings.gridLayout(sizes: sizes, size: geo.size)
            let rects = cards.indices.map { layout.rect($0, width: geo.size.width, height: geo.size.height, spacing: Self.spacing) }
            ZStack(alignment: .topLeading) {
                ForEach(Array(cards.enumerated()), id: \.element) { i, card in
                    let dragged = drag?.card == card
                    CardView(card: card, model: model, settings: settings)
                        .overlay { if settings.isEditing { EditOverlay(card: card, settings: settings, isTarget: drag?.drop?.target == i) } }
                        .frame(width: rects[i].width, height: rects[i].height)
                        .scaleEffect(dragged ? 0.96 : 1)
                        .opacity(dragged ? 0.5 : 1)
                        .offset(x: rects[i].minX + (dragged ? drag!.offset.width : 0),
                                y: rects[i].minY + (dragged ? drag!.offset.height : 0))
                        .zIndex(dragged ? 1 : 0)
                        .onTapGesture { if settings.isEditing { settings.selected = card } }
                        .gesture(dragGesture(i, cards: cards, rects: rects, sizes: sizes, layout: layout, size: geo.size), including: settings.isEditing ? .all : .subviews)
                        .animation(reduceMotion || dragged ? nil : .snappy(duration: 0.3), value: rects[i])
                }
                if let drag, drag.cards == cards, let drop = drag.drop {
                    let rect = drag.plan.map {
                        $0.layout.rect($0.destination, width: geo.size.width, height: geo.size.height, spacing: Self.spacing)
                    } ?? rects[drop.target]
                    dropGuide(drop.side, valid: drag.plan != nil)
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                        .allowsHitTesting(false).zIndex(2)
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

    private func dropGuide(_ side: GridDrop.Side, valid: Bool) -> some View {
        let label: (String, String)
        switch side {
        case .swap: label = (L("Swap", "Takas"), "arrow.left.arrow.right")
        case .left: label = (L("Left", "Sol"), "arrow.left")
        case .right: label = (L("Right", "Sağ"), "arrow.right")
        case .above: label = (L("Above", "Üst"), "arrow.up")
        case .below: label = (L("Below", "Alt"), "arrow.down")
        }
        let color: Color = valid ? .mint : .orange
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return shape.fill(color.opacity(0.2))
            .overlay(shape.strokeBorder(color, style: StrokeStyle(lineWidth: 3, dash: [9, 5])))
            .overlay {
                Label(valid ? label.0 : L("No space", "Yer yok"), systemImage: valid ? label.1 : "nosign")
                    .font(.headline).padding(10).background(color, in: Capsule()).foregroundStyle(.black)
            }
    }

    private func dragGesture(_ source: Int, cards: [CardID], rects: [CGRect], sizes: [CardSize?],
                             layout: BentoLayout, size: CGSize) -> some Gesture {
        func preview(_ g: DragGesture.Value) -> (GridDrop?, GridDrop.Plan?) {
            let drop = GridDrop(at: g.location, source: source, rects: rects, spacing: Self.spacing)
            if let drag, drag.cards == cards, drag.drop == drop { return (drop, drag.plan) }
            return (drop, drop?.plan(source: source, sizes: sizes, layout: layout, size: size))
        }
        return DragGesture(minimumDistance: 8, coordinateSpace: .named("grid"))
            .onChanged { g in
                settings.selected = cards[source]
                let (drop, plan) = preview(g)
                drag = (cards[source], g.translation, cards, drop, plan)
            }
            .onEnded { g in
                if drag?.cards == cards, let plan = preview(g).1 {
                    settings.applyDrop(plan, cards: cards, layout: layout, size: size)
                }
                drag = nil
            }
    }
}

private struct EditOverlay: View {
    let card: CardID
    let settings: AppSettings
    let isTarget: Bool

    var body: some View {
        let selected = settings.selected == card
        let border = isTarget ? Color.cyan : selected ? .green : .white.opacity(0.2)
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(border, lineWidth: isTarget || selected ? 3 : 1)
            .contentShape(Rectangle())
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
            .foregroundStyle(.white)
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
        .contextMenu {
            Button(L("Card appearance…", "Kart görünümü…")) { StyleWindow.show(card, settings: settings) }
            if card.kind.canGroup {
                GroupActions(card: card, settings: settings)
            }
            if card.kind.filterable {
                Button(L("Duplicate", "Çoğalt")) { settings.duplicate(card) }
            }
            Button(L("Remove", "Kaldır")) { settings.setShown(card, false) }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var smallContent: some View {
        switch kind {
        case .cpu:
            BigText(percent(model.cpu), size: 29)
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
            Text("↓ " + bytes(Int64(model.down), .file) + L("/s", "/sn"))
            Text("↑ " + bytes(Int64(model.up), .file) + L("/s", "/sn"))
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
            BigText(percent(model.cpu))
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
            LimitView(model: model, filter: filter, style: settings.limitStyle(for: card))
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
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(bytes(Int64(rate), .file) + L("/s", "/sn")).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
        }
        .font(.system(size: 26, weight: .semibold, design: .rounded))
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
