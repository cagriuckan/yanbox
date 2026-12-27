import SwiftUI

struct DashboardBar: View {
    let settings: AppSettings
    @State private var showingGroup = false
    @State private var showingCards = false
    @State private var showingThemes = false
    @State private var showingMore = false
    @State private var confirming = false

    @State private var visibility = BarVisibility()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var heldOpen: Bool {
        !settings.autoHideBar || settings.isEditing || showingThemes || showingCards || showingMore || showingGroup
    }

    var body: some View {
        let visible = heldOpen || visibility.revealed
        ZStack(alignment: .bottom) {
            if settings.autoHideBar && !CommandLine.arguments.contains("--snapshot") {
                BarTracking { edge, area in
                    visibility.update(edge: edge, area: area)
                    if heldOpen && area { visibility.revealed = true }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if visible {
                controls.padding(.bottom, 12)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(height: 76, alignment: .bottom)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: visible)
        .task(id: heldOpen || visibility.shouldOpen) {
            guard !heldOpen, !visibility.shouldOpen, visibility.revealed else { return }
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            if !heldOpen && !visibility.shouldOpen { visibility.revealed = false }
        }
        .onChange(of: settings.autoHideBar) { _, enabled in
            visibility = BarVisibility(revealed: enabled)
        }
    }

    private var controls: some View {
        HStack(spacing: 5) {
            control("square.grid.2x2", L("Cards", "Kartlar"), active: showingCards, label: !settings.isEditing) {
                showingCards.toggle()
            }
            .popover(isPresented: $showingCards, arrowEdge: .top) { library }
            if settings.isEditing {
                separator
                if let card = settings.selected {
                    if card.kind.canGroup {
                        control("square.stack.3d.up", L("Group", "Grupla"), active: showingGroup, label: true) {
                            showingGroup.toggle()
                        }.popover(isPresented: $showingGroup) {
                            GroupEditor(card: card, settings: settings, showing: $showingGroup)
                        }
                    }
                    control("paintbrush", L("Style", "Stil"), label: true) {
                        StyleWindow.show(card, settings: settings)
                    }
                } else {
                    Text(L("Drag to move, pull a corner or the gap between cards to resize", "Taşımak için sürükle, boyut için köşeden ya da kart arasından çek"))
                        .foregroundStyle(.secondary).padding(.horizontal, 10)
                }
                separator
            } else {
                control("paintpalette", L("Theme", "Tema"), active: showingThemes, label: true) {
                    showingThemes.toggle()
                }
                .popover(isPresented: $showingThemes, arrowEdge: .top) { themes }
            }
            control("ellipsis", L("More", "Diğer"), active: showingMore) {
                confirming = false
                showingMore.toggle()
            }
            .popover(isPresented: $showingMore, arrowEdge: .top) { more }
            if settings.isEditing {
                control("checkmark", L("Done", "Bitti"), active: true, label: true) { settings.isEditing = false }
            }
        }
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(.white)
        .padding(6)
        .background(GlassSurface(shape: Capsule(), toolbar: true))
        .fixedSize()
    }

    private var separator: some View {
        Rectangle().fill(.white.opacity(0.17)).frame(width: 1, height: 20).padding(.horizontal, 3)
    }

    private func control(_ icon: String, _ text: String, active: Bool = false, label: Bool = false,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 15, weight: .medium))
                if label { Text(text) }
            }.padding(.horizontal, label ? 11 : 0)
        }.buttonStyle(DockButton(active: active)).accessibilityLabel(text).help(text)
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 12) {
            if confirming {
                Text(L("Reset layout and card styles?", "Düzen ve kart stilleri sıfırlansın mı?")).font(.headline)
                Text(L("This also removes copies.", "Kopyalar da kaldırılacak.")).foregroundStyle(.secondary)
                HStack {
                    Button(L("Cancel", "Vazgeç")) { confirming = false }
                    Button(L("Reset", "Sıfırla"), role: .destructive) {
                        showingMore = false
                        settings.resetLayout()
                    }
                }
            } else {
                Toggle(L("Keep bar visible", "Çubuğu sabit tut"), isOn: Binding(
                    get: { !settings.autoHideBar }, set: { settings.autoHideBar = !$0 }))
                Toggle(L("Keep above other windows", "Diğer pencerelerin üstünde tut"), isOn: Binding(
                    get: { settings.alwaysOnTop }, set: { settings.alwaysOnTop = $0 }))
                Divider()
                Button(L("Reset cards…", "Kartları sıfırla…")) { confirming = true }
            }
        }.padding(18).fixedSize().environment(\.colorScheme, .dark)
    }

    private var themes: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Panel theme", "Panel teması")).font(.headline)
            HStack(spacing: 12) {
                ForEach(PanelTheme.allCases, id: \.self) { theme in
                    Button {
                        settings.theme = theme
                        showingThemes = false
                    } label: {
                        VStack {
                            Backdrop(theme: theme).frame(width: 76, height: 54).clipShape(RoundedRectangle(cornerRadius: 11))
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(.white.opacity(settings.theme == theme ? 1 : 0.15), lineWidth: 2))
                            Text(theme.label).font(.caption)
                        }
                    }.buttonStyle(.plain)
                }
            }
        }.padding(18).environment(\.colorScheme, .dark)
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(L("Cards", "Kartlar")).font(.headline).padding(6)
            ForEach(settings.libraryCards) { card in
                let kind = card.kind
                let look = settings.appearance(for: card)
                Button {
                    settings.setShown(card, !settings.isOnPanel(card))
                } label: {
                    HStack {
                        Image(systemName: look.symbol.isEmpty ? kind.symbol : look.symbol).frame(width: 22)
                        Text(settings.groupLabel(card)).lineLimit(1)
                        Spacer()
                        Image(systemName: settings.isOnPanel(card) ? "checkmark.circle.fill" : "plus.circle")
                            .foregroundStyle(settings.isOnPanel(card) ? Color.mint : .secondary)
                    }.padding(6).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(12).frame(width: 260).environment(\.colorScheme, .dark)
    }
}

private struct DockButton: ButtonStyle {
    let active: Bool
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 36, minHeight: 36)
            .foregroundStyle(active ? Color.black : .white)
            .background(active ? Color.mint : .white.opacity(hover ? 0.15 : 0.045), in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.55 : 1)
            .onHover { hover = $0 }
    }
}
