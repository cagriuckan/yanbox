import SwiftUI
import YanboxCore

private enum Logos {
    static let images: [String: NSImage] = {
        let folder = Bundle.main.url(forResource: "Logos", withExtension: nil)
            ?? Bundle.module.resourceURL!.appendingPathComponent("Logos")
        var result: [String: NSImage] = [:]
        for (tool, file) in [("Codex", "codex"), ("Claude Code", "claude"), ("GitHub", "github")] {
            result[tool] = NSImage(contentsOf: folder.appendingPathComponent(file + ".svg"))
        }
        return result
    }()
}

struct ProviderLogo: View {
    let name: String
    var size: CGFloat = 19
    var body: some View {
        if let icon = Logos.images[name] {
            Image(nsImage: icon).resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
        }
    }
}

struct ProviderControls: View {
    let card: CardID
    let settings: AppSettings
    @State private var showing = false

    var body: some View {
        let current = settings.filter(for: card)
        HStack(spacing: 4) {
            if card.kind == .limits {
                let next = settings.limitStyle(for: card).alternate
                Button { settings.toggleLimitStyle(for: card) } label: {
                    Image(systemName: next.symbol)
                        .font(.system(size: 16))
                        .frame(width: 26, height: 26).contentShape(Rectangle())
                }
                .foregroundStyle(.secondary)
                .help(next.label).accessibilityLabel(next.label)
            }
            Button { showing.toggle() } label: {
                HStack(spacing: 4) {
                    if current != .all { ProviderLogo(name: current.label, size: 17) }
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 18))
                }
                .padding(.horizontal, 5).frame(height: 26)
                .foregroundStyle(current == .all ? Color.secondary : .cyan)
                .contentShape(Rectangle())
            }
            .help(L("Filter by provider", "Sağlayıcıya göre filtrele") + " · " + current.label)
            .accessibilityLabel(L("Filter", "Filtre") + " · " + current.label)
            .popover(isPresented: $showing) {
                VStack(spacing: 2) {
                    ForEach(ProviderFilter.allCases, id: \.self) { provider in
                        Button {
                            settings.setFilter(provider, for: card)
                            showing = false
                        } label: {
                            HStack(spacing: 10) {
                                if provider == .all {
                                    Image(systemName: "square.grid.2x2").frame(width: 19)
                                } else { ProviderLogo(name: provider.label) }
                                Text(provider.label)
                                Spacer()
                                if current == provider { Image(systemName: "checkmark").foregroundStyle(.cyan) }
                            }
                            .padding(8).contentShape(Rectangle())
                            .background(.white.opacity(current == provider ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    if card.kind == .limits && current != .codex {
                        Divider().padding(.vertical, 5)
                        Text(L("Read Claude limits from", "Claude limiti kaynağı")).font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                        ForEach(ClaudeSource.allCases, id: \.self) { source in
                            let selected = settings.claudeSource(for: card) == source
                            Button {
                                settings.setClaudeSource(source, for: card)
                                showing = false
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: source.symbol).frame(width: 19)
                                    Text(source.label)
                                    Spacer()
                                    if selected { Image(systemName: "checkmark").foregroundStyle(.cyan) }
                                }
                                .padding(8).contentShape(Rectangle())
                                .background(.white.opacity(selected ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }.buttonStyle(.plain).frame(width: 212).padding(8).environment(\.colorScheme, .dark)
            }
            Button { settings.duplicate(card) } label: {
                Image(systemName: "plus.square.on.square").font(.system(size: 16))
                    .frame(width: 26, height: 26).contentShape(Rectangle())
            }
            .foregroundStyle(.secondary)
            .help(L("Duplicate card", "Kartı çoğalt"))
            .accessibilityLabel(L("Duplicate card", "Kartı çoğalt"))
        }.buttonStyle(.plain)
    }
}
