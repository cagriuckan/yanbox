import Foundation

/// Claude Desktop and the terminal can use different accounts, each with its own limits.
public enum ClaudeSource: String, CaseIterable, Sendable {
    /// The newest reading that belongs to the account in Claude Desktop.
    case automatic
    case app, terminal
}

public struct ClaudeLimits: Sendable {
    public let quotas: [Quota]
    public let measured: Date?

    public var desktopSnapshot = false

    public init(quotas: [Quota], measured: Date?, desktopSnapshot: Bool = false) {
        self.quotas = quotas
        self.measured = measured
        self.desktopSnapshot = desktopSnapshot
    }

    /// Claude Desktop and the CLI can be signed into different accounts in the same organization.
    public static func read(root: URL = FileManager.default.homeDirectoryForCurrentUser,
                            now: Date = Date(), source: ClaudeSource = .automatic) -> ClaudeLimits {
        if source == .terminal { return terminal(root: root, now: now) }
        let folder = root.appendingPathComponent("Library/Application Support/Claude")
        let config = folder.appendingPathComponent("config.json")
        let empty = ClaudeLimits(quotas: [], measured: nil)
        let cli = (try? Data(contentsOf: root.appendingPathComponent(".claude.json"))).flatMap {
            try? JSONDecoder().decode(Config.self, from: $0).oauthAccount
        }
        let desktopAccount = (try? Data(contentsOf: config)).flatMap {
            try? JSONDecoder().decode(DesktopAccount.self, from: $0)
        }
        if let account = desktopAccount {
            let cache = root.appendingPathComponent("Library/Caches/io.github.yanbox.Yanbox")
            let scope = accountScope(account, folder: cache, now: now)
            let verified = observation(folder: cache, account: account, since: scope, now: now)
            let history = desktop(root: root, now: now, org: account.lastActiveOrgUuid, since: scope)
            // A newer observation is eligible only within this account's observed lifetime.
            var choices = [verified, history].compactMap { $0 }
            if source == .automatic && cli?.accountUuid == account.lastKnownAccountUuid && cli?.organizationUuid == account.lastActiveOrgUuid {
                let reading = terminal(root: root, now: now)
                if let date = reading.measured, date >= scope { choices.append(reading) }
            }
            return choices.max { ($0.measured ?? .distantPast) < ($1.measured ?? .distantPast) } ?? empty
        }
        if FileManager.default.fileExists(atPath: config.path) { return empty }
        let reading = source == .app ? empty : terminal(root: root, now: now)
        guard let history = desktop(root: root, now: now, org: cli?.organizationUuid, since: .distantPast),
              let date = history.measured, date > (reading.measured ?? .distantPast) else { return reading }
        return history
    }

    private struct DesktopAccount: Codable, Equatable {
        let lastKnownAccountUuid: String
        let lastActiveOrgUuid: String
    }
    private struct Scope: Codable {
        let account: DesktopAccount
        let since: TimeInterval
    }
    private struct Observation: Decodable {
        let account: DesktopAccount
        let measured: TimeInterval
        let windows: [String: Window]
    }

    private static func accountScope(_ account: DesktopAccount, folder: URL, now: Date) -> Date {
        let url = folder.appendingPathComponent("claude-scope.json")
        if let data = try? Data(contentsOf: url), let scope = try? JSONDecoder().decode(Scope.self, from: data),
           scope.account == account, scope.since <= now.timeIntervalSince1970 {
            return Date(timeIntervalSince1970: scope.since)
        }
        // History v2 lacks an account ID. Don't inherit pre-switch samples.
        let scope = Scope(account: account, since: now.timeIntervalSince1970)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                  attributes: [.posixPermissions: 0o700])
        try? JSONEncoder().encode(scope).write(to: url, options: .atomic)
        return now
    }

    private static func observation(folder: URL, account: DesktopAccount, since: Date, now: Date) -> ClaudeLimits? {
        let file = folder.appendingPathComponent("claude-observation.json")
        guard let data = try? Data(contentsOf: file),
              let sample = try? JSONDecoder().decode(Observation.self, from: data),
              sample.account == account else { return nil }
        let date = Date(timeIntervalSince1970: sample.measured)
        guard date >= since, date <= now else { return nil }
        let quotas = windows(sample.windows, now: now)
        return quotas.isEmpty ? nil : ClaudeLimits(quotas: quotas, measured: date, desktopSnapshot: true)
    }

    private static func terminal(root: URL, now: Date) -> ClaudeLimits {
        let file = root.appendingPathComponent(".claude/yanbox/limits.json")
        guard let data = try? Data(contentsOf: file),
              let windows = try? JSONDecoder().decode([String: Window?].self, from: data) else {
            return ClaudeLimits(quotas: [], measured: nil)
        }
        let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        return ClaudeLimits(quotas: Self.windows(windows, now: now), measured: date)
    }

    private static func windows(_ windows: [String: Window?], now: Date) -> [Quota] {
        current([("five_hour", 300), ("seven_day", 10080)].compactMap { key, minutes in
            guard let window = windows[key] ?? nil, (0...100).contains(window.used_percentage) else { return nil }
            if window.resets_at <= now.timeIntervalSince1970 { return outdated(minutes) }
            return Quota(minutes: minutes, remaining: 1 - window.used_percentage / 100,
                         reset: Date(timeIntervalSince1970: window.resets_at))
        })
    }

    private static func outdated(_ minutes: Int) -> Quota {
        Quota(minutes: minutes, remaining: 0, reset: nil, expired: true)
    }

    /// An expired window keeps its place beside a current one. On its own it says nothing.
    private static func current(_ quotas: [Quota]) -> [Quota] {
        quotas.allSatisfy(\.expired) ? [] : quotas
    }

    private static func desktop(root: URL, now: Date, org: String?, since: Date) -> ClaudeLimits? {
        let file = root.appendingPathComponent("Library/Application Support/Claude/plan-usage-history.json")
        guard let data = try? Data(contentsOf: file),
              let history = try? JSONDecoder().decode(History.self, from: data),
              history.version == 2, !history.samples.isEmpty else { return nil }
        guard org != nil || Set(history.samples.map(\.org)).count == 1 else { return nil }
        guard let latest = history.samples.filter({ sample in
            (org == nil || sample.org == org) && sample.t <= now.timeIntervalSince1970 * 1000 &&
            sample.t >= since.timeIntervalSince1970 * 1000 &&
            (sample.u.fh != nil || sample.u.sd != nil)
        }).max(by: { $0.t < $1.t }) else { return nil }

        let date = Date(timeIntervalSince1970: latest.t / 1000)
        let quotas = current([(300, latest.u.fh), (10080, latest.u.sd)].compactMap { minutes, used in
            guard let used, (0...100).contains(used) else { return nil }
            if now.timeIntervalSince(date) >= Double(minutes * 60) { return outdated(minutes) }
            return Quota(minutes: minutes, remaining: 1 - used / 100, reset: nil)
        })
        return quotas.isEmpty ? nil : ClaudeLimits(quotas: quotas, measured: date, desktopSnapshot: true)
    }

    private struct Config: Decodable {
        struct Account: Decodable { let organizationUuid: String?; let accountUuid: String? }
        let oauthAccount: Account?
    }
    private struct History: Decodable {
        let version: Int
        let samples: [Sample]
        struct Sample: Decodable {
            let t: Double
            let org: String
            let u: Usage
        }
        struct Usage: Decodable {
            let fh: Double?
            let sd: Double?
        }
    }
    private struct Window: Decodable {
        let used_percentage: Double
        let resets_at: Double
    }
}
