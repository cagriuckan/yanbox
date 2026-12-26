import SwiftUI
import YanboxCore

struct DashboardView: View {
    let model: DashboardModel
    let settings: AppSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            if settings.isEditing { EditBar(model: model, settings: settings) }
            CardGrid(model: model, settings: settings)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            if !settings.isEditing {
                Button { settings.isEditing = true } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 40, height: 40)
                        .background(.white.opacity(0.1), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.8))
                .help(L("Customize", "Özelleştir"))
                .accessibilityLabel(L("Customize", "Özelleştir"))
                .padding(28)
            }
        }
        .background(Color(red: 0.04, green: 0.045, blue: 0.06))
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: settings.isEditing)
    }
}

struct CardGrid: View {
    static let spacing = 14.0
    let model: DashboardModel
    let settings: AppSettings
    @State private var drag: (card: CardKind, offset: CGSize, target: CardKind?)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let cards = settings.cards(hasBattery: model.battery != nil)
        GeometryReader { geo in
            let layout = BentoLayout(sizes: cards.map { settings.sizes[$0] }, width: geo.size.width, height: geo.size.height)
            let rects = cards.indices.map { layout.rect($0, width: geo.size.width, height: geo.size.height, spacing: Self.spacing) }
            ZStack(alignment: .topLeading) {
                ForEach(Array(cards.enumerated()), id: \.element) { i, card in
                    let dragged = drag?.card == card
                    CardView(kind: card, model: model)
                        .overlay { if settings.isEditing { EditOverlay(card: card, settings: settings, isTarget: drag?.target == card) } }
                        .frame(width: rects[i].width, height: rects[i].height)
                        .scaleEffect(dragged ? 0.96 : 1)
                        .opacity(dragged ? 0.85 : 1)
                        .offset(x: rects[i].minX + (dragged ? drag!.offset.width : 0),
                                y: rects[i].minY + (dragged ? drag!.offset.height : 0))
                        .zIndex(dragged ? 1 : 0)
                        .onTapGesture { if settings.isEditing { settings.selected = card } }
                        .gesture(dragGesture(card, cards: cards, rects: rects), including: settings.isEditing ? .all : .subviews)
                        .animation(reduceMotion || dragged ? nil : .snappy(duration: 0.3), value: rects[i])
                }
                if cards.isEmpty {
                    Text(L("No cards. Add one with the customize button.", "Kart yok. Özelleştir düğmesinden ekleyebilirsin."))
                        .font(.system(size: 20)).foregroundStyle(.white.opacity(0.7))
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .coordinateSpace(name: "grid")
        }
    }

    private func dragGesture(_ card: CardKind, cards: [CardKind], rects: [CGRect]) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named("grid"))
            .onChanged { g in
                settings.selected = card
                let over = rects.firstIndex { $0.contains(g.location) }.map { cards[$0] }
                drag = (card, g.translation, over == card ? nil : over)
            }
            .onEnded { _ in
                if let target = drag?.target { settings.move(card, to: target) }
                drag = nil
            }
    }
}

/// The bar above the cards while customizing: cards to add back, reset and done.
private struct EditBar: View {
    let model: DashboardModel
    let settings: AppSettings

    var body: some View {
        let removed = settings.removedCards(hasBattery: model.battery != nil)
        HStack(spacing: 10) {
            if removed.isEmpty {
                Text(L("Click a card to resize it, drag to move it", "Boyutlandırmak için karta tıkla, taşımak için sürükle"))
                    .foregroundStyle(.white.opacity(0.7))
            } else {
                Text(L("Add:", "Ekle:")).foregroundStyle(.white.opacity(0.7))
                ForEach(removed) { card in
                    Button { settings.setShown(card, true) } label: { Label(card.title, systemImage: "plus").lineLimit(1) }
                        .buttonStyle(Pill())
                }
            }
            Spacer()
            Button(L("Reset", "Sıfırla")) { settings.resetLayout() }.buttonStyle(Pill())
            Button(L("Done", "Bitti")) { settings.isEditing = false }.buttonStyle(Pill(isOn: true))
        }
        .font(.system(size: 16, weight: .medium))
        .foregroundStyle(.white)
        .frame(height: 40)
    }
}

/// Drawn on each card while customizing. The size controls appear on the selected card.
private struct EditOverlay: View {
    let card: CardKind
    let settings: AppSettings
    let isTarget: Bool

    var body: some View {
        let selected = settings.selected == card
        let size = settings.sizes[card]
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
            .overlay(alignment: .bottom) {
                if selected {
                    HStack(spacing: 4) {
                        Button(L("Auto", "Oto")) { settings.setWidth(nil, of: card) }
                            .buttonStyle(Pill(isOn: size == nil, compact: true))
                            .help(L("Fit automatically", "Otomatik sığdır"))
                        ForEach(1...4, id: \.self) { w in
                            Button(["¼", "½", "¾", "1"][w - 1]) { settings.setWidth(w, of: card) }
                                .buttonStyle(Pill(isOn: size?.width == w, compact: true))
                                .help(L("Width", "Genişlik"))
                                .accessibilityLabel(L("Width \(w) of 4", "Genişlik 4'te \(w)"))
                        }
                        Button { settings.toggleTall(card) } label: { Image(systemName: "arrow.up.and.down") }
                            .buttonStyle(Pill(isOn: size?.height == 2, compact: true))
                            .help(L("Double height", "Çift yükseklik"))
                            .accessibilityLabel(L("Double height", "Çift yükseklik"))
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .padding(6)
                    .background(Color(white: 0.16), in: Capsule())
                    .fixedSize()
                    .padding(.bottom, 12)
                }
            }
            .foregroundStyle(.white)
    }
}

private struct Pill: ButtonStyle {
    var isOn = false
    var compact = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, compact ? 10 : 16)
            .frame(minWidth: 36, minHeight: 34)
            .background(isOn ? Color.green : .white.opacity(0.12), in: Capsule())
            .foregroundStyle(isOn ? .black : .white)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

struct CardView: View {
    let kind: CardKind
    let model: DashboardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(kind.title, systemImage: kind.symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
            VStack(alignment: .leading, spacing: 8) { content }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .clock:
            TimelineView(.everyMinute) { t in
                VStack(alignment: .leading, spacing: 4) {
                    BigText(t.date.formatted(date: .omitted, time: .shortened), size: 96)
                    Text(t.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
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
            if model.sessions.isEmpty {
                Detail(L("No sessions in the last 12 hours", "Son 12 saatte oturum yok"))
            } else {
                FittingRows(model.sessions) { SessionRow(session: $0) }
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
private func percent(_ v: Double) -> String { v.formatted(.percent.precision(.fractionLength(0))) }
private func bytes(_ v: Int64, _ style: ByteCountFormatStyle.Style) -> String { v.formatted(.byteCount(style: style)) }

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
    let row: (Item) -> Row
    init(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) { self.items = items; self.row = row }
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                ForEach(items.prefix(max(1, Int(geo.size.height / 36)))) { row($0).frame(height: 36) }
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

private struct SessionRow: View {
    let session: ClaudeSession
    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(session.project).lineLimit(1)
            Spacer()
            Text(label).foregroundStyle(color).fixedSize()
        }
        .font(.system(size: 20))
    }
    private var color: Color {
        switch session.state {
        case .working: .green
        case .waiting: .orange
        case .idle: .white.opacity(0.45)
        }
    }
    private var label: String {
        switch session.state {
        case .working: L("Working", "Çalışıyor")
        case .waiting: L("Your turn", "Seni bekliyor")
        case .idle: L("Idle", "Boşta")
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
