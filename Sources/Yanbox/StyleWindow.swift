import SwiftUI
import UniformTypeIdentifiers

/// A separate key window keeps normal dashboard clicks nonactivating.
@MainActor final class StyleWindow: NSPanel {
    private static var current: StyleWindow?
    override var canBecomeKey: Bool { true }

    static func show(_ card: CardID, settings: AppSettings) {
        current?.close()
        let panel = StyleWindow(contentRect: NSRect(x: 0, y: 0, width: 432, height: 540),
                                styleMask: [.titled, .closable], backing: .buffered, defer: false)
        current = panel
        panel.title = L("Card appearance", "Kart görünümü")
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = settings.alwaysOnTop ? .statusBar : .floating
        panel.appearance = NSAppearance(named: .darkAqua)
        let editor = StyleEditor(card: card, theme: settings.theme, draft: settings.appearance(for: card)) { look in
            if let look { settings.setAppearance(look, for: card) }
            current?.close()
        }
        let host = NSHostingView(rootView: editor.environment(\.locale, appLocale))
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) {
            let bounds = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: bounds.midX - panel.frame.width / 2, y: bounds.midY - panel.frame.height / 2))
        } else { panel.center() }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    override func close() {
        super.close()
        if Self.current === self { Self.current = nil }
    }
}

private struct StyleEditor: View {
    let card: CardID
    let theme: PanelTheme
    @State var draft: CardAppearance
    let finish: (CardAppearance?) -> Void
    @State private var invalidImage = false
    private let symbols = ["sparkles", "brain", "bolt.fill", "star.fill", "heart.fill", "moon.stars.fill",
                           "sun.max.fill", "cloud.fill", "clock", "calendar", "hourglass", "timer",
                           "terminal", "chevron.left.forwardslash.chevron.right", "cpu", "memorychip", "internaldrive", "wifi",
                           "waveform", "chart.bar.fill", "gauge.with.dots.needle.50percent", "bubble.left.and.bubble.right",
                           "folder.fill", "tray.fill", "bell.fill", "flag.fill", "flame.fill", "leaf.fill", "globe", "music.note"]
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                if draft.symbol.isEmpty && card.kind == .github { ProviderLogo(name: "GitHub", size: 22) }
                else { Image(systemName: draft.symbol.isEmpty ? card.kind.symbol : draft.symbol)
                        .foregroundStyle(draft.color ?? .white) }
                Text(draft.title(card)).lineLimit(1)
                Spacer()
            }
            .font(.system(size: 19, weight: .semibold))
            .padding(20).frame(height: 76)
            .background(GlassSurface(shape: RoundedRectangle(cornerRadius: 17), appearance: draft))
            .background(Backdrop(theme: theme).clipShape(RoundedRectangle(cornerRadius: 17)))
            TextField(card.title, text: $draft.name).textFieldStyle(.roundedBorder).controlSize(.large)
                .accessibilityLabel(L("Card name", "Kart adı"))
            HStack {
                Text(L("Icon", "Simge")).font(.headline)
                Spacer()
                Button(L("Default", "Varsayılan")) { draft.symbol = "" }.buttonStyle(.link)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 10), spacing: 6) {
                ForEach(symbols, id: \.self) { symbol in
                    Button { draft.symbol = symbol } label: {
                        Image(systemName: symbol).font(.system(size: 15)).frame(width: 32, height: 32)
                            .background(.white.opacity(draft.symbol == symbol ? 0.28 : 0.06), in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain).help(symbol)
                }
            }
            Text(L("Background", "Arka plan")).font(.headline)
            Picker("", selection: $draft.finish) {
                ForEach(CardFinish.allCases, id: \.self) { mode in Text(mode.label).tag(mode) }
            }.pickerStyle(.segmented).labelsHidden()
            HStack {
                if draft.finish == .photo {
                    Button(L("Choose image…", "Görsel seç…")) { chooseImage() }
                    Text(draft.imagePath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? L("No file selected", "Dosya seçilmedi"))
                        .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                }
                else {
                    Text(L("Choose a colour below or keep the default.", "Aşağıdan renk seç veya varsayılanı koru."))
                        .font(.callout).foregroundStyle(.secondary)
                }
            }.frame(height: 22)
            Text(L("Tint", "Renk")).font(.headline)
            HStack(spacing: 7) {
                ForEach(-1..<CardAppearance.palette.count, id: \.self) { index in
                    Button { draft.tint = index < 0 ? nil : index } label: {
                        Circle().fill(index < 0 ? .clear : CardAppearance.palette[index]).frame(width: 20, height: 20)
                            .overlay { if index < 0 { Image(systemName: "circle.slash") } }
                            .padding(3).overlay(Circle().stroke(.white.opacity((draft.tint ?? -1) == index ? 1 : 0.1), lineWidth: 1.5))
                    }.buttonStyle(.plain)
                }
            }
            Divider()
            HStack {
                Button(L("Reset style", "Stili sıfırla")) { draft = CardAppearance() }
                Spacer()
                Button(L("Cancel", "Vazgeç")) { finish(nil) }.keyboardShortcut(.cancelAction)
                Button(L("Save", "Kaydet")) { finish(draft) }.keyboardShortcut(.defaultAction)
                    .disabled(draft.finish == .photo && draft.imagePath == nil)
            }
        }
        .padding(20).frame(width: 438).fixedSize(horizontal: true, vertical: true)
        .background(Color(white: 0.125))
        .environment(\.colorScheme, .dark)
        .alert(L("Cannot read this image", "Bu görsel okunamadı"), isPresented: $invalidImage) {
            Button(L("OK", "Tamam")) {}
        }
    }

    private func chooseImage() {
        let dialog = NSOpenPanel()
        dialog.allowedContentTypes = [.png, .jpeg, .heic, .tiff, .webP]
        dialog.allowsMultipleSelection = false
        guard dialog.runModal() == .OK, let url = dialog.url else { return }
        guard NSImage(contentsOf: url) != nil else { invalidImage = true; return }
        draft.imagePath = url.path
    }
}
