import Foundation
import SQLite3

/// Only use explicit chat names. The "title" column can contain the entire first prompt.
enum ChatIndex {
    struct Entry {
        let file: URL
        let name: String?
    }

    static func recent(root: URL, now: Date, names: Bool) -> [Entry]? {
        let base = root.deletingLastPathComponent()
        let files = try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)
        guard let db = files?.filter({ $0.lastPathComponent.hasPrefix("state_") && $0.pathExtension == "sqlite" })
            .max(by: { $0.path.localizedStandardCompare($1.path) == .orderedAscending }) else { return nil }
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        guard sqlite3_open_v2(db.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        let query = """
        SELECT rollout_path, \(names ? "name" : "NULL") FROM threads
        WHERE archived = 0 AND agent_path IS NULL AND updated_at >= ?
        ORDER BY updated_at DESC LIMIT 16
        """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(handle, query, -1, &statement, nil) == SQLITE_OK else { return nil }
        sqlite3_bind_int64(statement, 1, Int64(now.timeIntervalSince1970 - 43200))
        var entries: [Entry] = []
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return entries }
            guard code == SQLITE_ROW else { return nil }
            guard let path = sqlite3_column_text(statement, 0) else { continue }
            let file = URL(fileURLWithPath: String(cString: path)).resolvingSymlinksInPath()
            guard file.path.hasPrefix(root.resolvingSymlinksInPath().path + "/"), file.pathExtension == "jsonl" else { continue }
            let name = sqlite3_column_text(statement, 1).map { String(cString: $0) }
            entries.append(Entry(file: file, name: name))
        }
    }
}
