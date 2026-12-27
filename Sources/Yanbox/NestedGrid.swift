import SwiftUI
import YanboxCore

extension AppSettings {
    func stepSlide(in group: CardID, by step: Int) {
        let items = availableChildren(group)
        guard items.count > 1, let active = visibleChildren(group).first,
              let index = items.firstIndex(of: active) else { return }
        selectSlide(items[(index + step + items.count) % items.count], in: group)
        slideDirections[group] = step // Wrapping round keeps the direction of the step.
    }

    func groupLabel(_ card: CardID) -> String {
        let look = appearance(for: card)
        if let children = groups[card], look.name.isEmpty {
            return children.map { appearance(for: $0).title($0) }.joined(separator: " + ")
        }
        return look.title(card)
    }

    func candidates(for card: CardID) -> [CardID] {
        libraryCards.filter { $0 != card && $0.kind.canGroup && parent(of: $0) == nil && isOnPanel($0) }
    }
}

struct GroupActions: View {
    let card: CardID
    let settings: AppSettings

    @ViewBuilder var body: some View {
        if let parent = settings.parent(of: card) {
            let members = settings.availableChildren(parent)
            Button(L("Move earlier", "Öne taşı")) { settings.moveChild(card, by: -1) }
                .disabled(members.first == card)
            Button(L("Move later", "Arkaya taşı")) { settings.moveChild(card, by: 1) }
                .disabled(members.last == card)
            Button(L("Move out of group", "Gruptan çıkar")) { settings.detach(card) }
        } else {
            Menu(card.kind == .group ? L("Add to group", "Gruba ekle") : L("Group with", "Birlikte grupla")) {
                ForEach(settings.candidates(for: card)) { candidate in
                    Button(settings.groupLabel(candidate)) { settings.group(card, with: candidate) }
                }
            }.disabled(settings.candidates(for: card).isEmpty)
        }
        if card.kind == .group {
            Button(settings.isSlider(card) ? L("Switch to grid", "Izgaraya geç") : L("Switch to slider", "Slayta geç")) {
                settings.setSlider(!settings.isSlider(card), for: card)
            }
            Button(L("Ungroup", "Grubu çöz")) { settings.ungroup(card) }
        }
    }
}

struct GroupEditor: View {
    let card: CardID
    let settings: AppSettings
    @Binding var showing: Bool
    @State private var newSlider = false

    var body: some View {
        let members = settings.groups[card] ?? []
        let candidates = settings.candidates(for: card)
        VStack(alignment: .leading, spacing: 10) {
            if !members.isEmpty || !candidates.isEmpty {
                Picker(L("Layout", "Düzen"), selection: Binding(
                    get: { members.isEmpty ? newSlider : settings.isSlider(card) },
                    set: { enabled in
                        if members.isEmpty { newSlider = enabled }
                        else { settings.setSlider(enabled, for: card) }
                    }
                )) {
                    Text(L("Grid", "Izgara")).tag(false)
                    Text(L("Slider", "Slayt")).tag(true)
                }.pickerStyle(.segmented)
            }
            if !members.isEmpty {
                Text(L("Inside this group", "Grubun içindekiler")).font(.headline)
                ForEach(members) { child in
                    HStack(spacing: 8) {
                        label(child)
                        Button { settings.moveChild(child, by: -1) } label: { Image(systemName: "chevron.up") }
                            .disabled(child == members.first).help(L("Move earlier", "Öne taşı"))
                        Button { settings.moveChild(child, by: 1) } label: { Image(systemName: "chevron.down") }
                            .disabled(child == members.last).help(L("Move later", "Arkaya taşı"))
                        Button {
                            showing = false
                            settings.detach(child)
                        } label: { Image(systemName: "arrow.up.right.square") }
                            .help(L("Move out of group", "Gruptan çıkar"))
                    }
                }
                Divider()
            }
            if !candidates.isEmpty {
                Text(members.isEmpty ? L("Group with", "Birlikte grupla") : L("Add to group", "Gruba ekle")).font(.headline)
                ForEach(candidates) { candidate in
                    Button {
                        showing = false
                        settings.group(card, with: candidate, slider: newSlider)
                    } label: {
                        HStack {
                            label(candidate)
                            Image(systemName: "plus.circle").foregroundStyle(.mint)
                        }.padding(.vertical, 4).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            } else if members.isEmpty {
                Text(L("Show another core card first.", "Önce başka bir sistem kartı aç."))
            }
            if !members.isEmpty {
                Divider()
                Button(L("Ungroup", "Grubu çöz")) {
                    showing = false
                    settings.ungroup(card)
                }
            }
        }.padding(16).frame(width: 318).environment(\.colorScheme, .dark)
    }

    @ViewBuilder private func label(_ item: CardID) -> some View {
        let look = settings.appearance(for: item)
        Image(systemName: look.symbol.isEmpty ? item.kind.symbol : look.symbol).frame(width: 20)
        Text(settings.groupLabel(item)).lineLimit(1)
            .foregroundStyle(settings.isShown(item) ? .primary : .secondary)
        Spacer(minLength: 0)
        if !settings.isShown(item) {
            Button { settings.setShown(item, true) } label: { Image(systemName: "eye.slash") }
                .help(L("Hidden. Click to show.", "Gizli. Göstermek için tıkla."))
        }
    }
}

struct NestedGrid: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let group: CardID
    let model: DashboardModel
    let settings: AppSettings

    var body: some View {
        let items = settings.visibleChildren(group)
        GeometryReader { geo in
            if !items.isEmpty {
                let size = geo.size
                let layout = BentoLayout(sizes: Array(repeating: nil, count: items.count),
                                         width: size.width, height: size.height * 1.4)
                ZStack(alignment: .topLeading) {
                    ForEach(Array(items.enumerated()), id: \.element) { index, child in
                        let rect = layout.rect(index, width: size.width, height: size.height, spacing: 7)
                        let width = max(1, rect.width), height = max(1, rect.height)
                        let compact = child.kind != .group && (height < 194 || width < 190)
                        let scale = min(1, width / 156, height / (compact ? 98 : 160))
                        AnyView(CardView(card: child, model: model, settings: settings, nested: true, compact: compact))
                            .frame(width: width / scale, height: height / scale)
                            .scaleEffect(scale)
                            .frame(width: width, height: height)
                            .clipped()
                            .contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 24).onEnded { drag in
                                let delta = drag.translation
                                guard abs(delta.width) > max(32, abs(delta.height)) else { return }
                                settings.stepSlide(in: group, by: delta.width < 0 ? 1 : -1)
                            }, including: settings.isSlider(group) && !settings.isEditing && settings.availableChildren(group).count > 1 ? .all : .subviews)
                            .offset(x: rect.minX, y: rect.minY)
                            .transition(.asymmetric(insertion: .offset(x: 16 * CGFloat(settings.slideDirections[group] ?? 1)).combined(with: .opacity), removal: .identity))
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .clipped()
                .animation(settings.isSlider(group) && !reduceMotion ? .easeOut(duration: 0.18) : nil, value: items)
            }
        }
    }
}

struct SlideControls: View {
    let group: CardID
    let settings: AppSettings

    var body: some View {
        let items = settings.availableChildren(group)
        let current = settings.visibleChildren(group).first
        if items.count > 1 {
            HStack(spacing: 0) {
                arrow(-1)
                ForEach(items) { item in
                    let selected = current == item
                    Button { settings.selectSlide(item, in: group) } label: {
                        Capsule().fill(selected ? Color.mint : .white.opacity(0.4))
                            .frame(width: selected ? 14 : 5, height: 5)
                            .frame(width: selected ? 20 : 12, height: 24)
                            .contentShape(Rectangle())
                    }
                    .help(settings.groupLabel(item))
                    .accessibilityLabel(settings.groupLabel(item))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                arrow(1)
            }
            .buttonStyle(.plain)
            .background(.black.opacity(0.22), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.13)))
            .fixedSize()
        }
    }

    private func arrow(_ step: Int) -> some View {
        let title = step < 0 ? L("Previous slide", "Önceki slayt") : L("Next slide", "Sonraki slayt")
        return Button { settings.stepSlide(in: group, by: step) } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }.help(title).accessibilityLabel(title)
    }
}
