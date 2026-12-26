import Foundation

public struct DisplayInfo: Equatable, Sendable {
    public let id: String
    public let name: String
    public let isBuiltin: Bool

    public init(id: String, name: String, isBuiltin: Bool) {
        self.id = id
        self.name = name
        self.isBuiltin = isBuiltin
    }
}

public enum DisplayPicker {
    /// Decides which display carries the panel, or nil when the panel should stay hidden.
    /// - Parameter preferredID: nil means automatic: the MacBook's own display.
    public static func pick(from displays: [DisplayInfo], preferredID: String?, onlyWithSecondDisplay: Bool) -> DisplayInfo? {
        if onlyWithSecondDisplay && displays.count < 2 { return nil }
        if let preferredID { return displays.first { $0.id == preferredID } }
        return displays.first { $0.isBuiltin }
    }
}
