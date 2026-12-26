import Foundation

enum ProviderFilter: String, CaseIterable {
    case all, codex = "Codex", claude = "Claude Code"
    var label: String { self == .all ? L("All", "Hepsi") : rawValue }
    func includes(_ tool: String) -> Bool { self == .all || rawValue == tool }
}

extension CardKind {
    static var baseKinds: [CardKind] { allCases.filter { $0 != .group } }
    var canGroup: Bool { !filterable && self != .github }
    var filterable: Bool { self == .limits || self == .claude }
}

/// A base card keeps its original preferences key. Only copies have a suffix.
struct CardID: Hashable, Identifiable {
    let kind: CardKind
    let rawValue: String
    var id: String { rawValue }
    var isCopy: Bool { kind.filterable && rawValue != kind.rawValue }
    var title: String { kind.title }

    init(_ kind: CardKind, copy: Bool = false) {
        self.kind = kind
        rawValue = kind.rawValue + (copy ? ":" + UUID().uuidString : "")
    }

    init?(rawValue: String) {
        let parts = rawValue.components(separatedBy: ":")
        guard let kind = CardKind(rawValue: parts[0]),
              parts.count == 1 || (parts.count == 2 && (kind.filterable || kind == .group) && UUID(uuidString: parts[1]) != nil) else { return nil }
        guard kind != .group || parts.count == 2 else { return nil }
        self.kind = kind
        self.rawValue = rawValue
    }
}
