import Foundation

struct Review: Decodable, Identifiable, Sendable {
    let number: Int
    let url: URL
    let repository: Repository
    let commits: Commits?
    var id: URL { url }
    struct Repository: Decodable { let name: String }
    struct Commits: Decodable {
        let nodes: [Node]
        struct Node: Decodable { let commit: Commit }
        struct Commit: Decodable { let statusCheckRollup: Rollup? }
        struct Rollup: Decodable { let state: String }
    }
    var checks: String? { commits?.nodes.first?.commit.statusCheckRollup?.state }
}

struct ReviewQueue: Decodable, Sendable {
    let issueCount: Int
    let nodes: [Review]
    private struct Response: Decodable {
        let data: ResultData
        struct ResultData: Decodable { let search: ReviewQueue }
    }

    static func fetch() async throws -> Self {
        let process = Process()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try run(process)
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }

    private static func run(_ process: Process) throws -> Self {
        let paths = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/opt/local/bin/gh"]
        guard let path = paths.first(where: FileManager.default.isExecutableFile) else { throw Failure.missing }
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        let query = """
        query { search(query:"is:pr is:open review-requested:@me", type:ISSUE, first:5) {
          issueCount nodes { ... on PullRequest { number url repository { name }
            commits(last:1) { nodes { commit { statusCheckRollup { state } } } }
          } }
        } }
        """
        process.arguments = ["api", "--hostname", "github.com", "graphql", "-f", "query=" + query]
        process.environment = ProcessInfo.processInfo.environment.merging(["GH_PROMPT_DISABLED":"1", "GH_NO_UPDATE_NOTIFIER":"1"]) { _, new in new }
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try Task.checkCancellation()
        try process.run()
        if Task.isCancelled && process.isRunning { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20) {
            if process.isRunning { process.terminate() }
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.unavailable }
        return try JSONDecoder().decode(Response.self, from: data).data.search
    }
    enum Failure: Error { case missing, unavailable }
}
