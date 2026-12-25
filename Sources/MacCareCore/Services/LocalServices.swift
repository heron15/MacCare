// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum ServiceAction: String, Sendable, CaseIterable {
    case start, stop, restart
}

/// A program Homebrew keeps running in the background, such as a database.
public struct BackgroundService: Sendable, Equatable, Identifiable {
    public enum State: Sendable, Equatable {
        case running, stopped
        /// It was started but ended with an error.
        case failed
    }

    public let name: String
    public let state: State

    public var id: String { name }
}

/// A Docker container on this Mac.
public struct DockerContainer: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let image: String
    public let isRunning: Bool
    /// Docker's own words, such as `Up 2 hours`.
    public let status: String
    /// Ports of this Mac that lead into the container.
    public let ports: [Int]
    /// The Compose project it belongs to, if any.
    public let project: String?
}

/// Everything that can be started and stopped, read in one go.
public struct ServiceList: Sendable, Equatable {
    public var hasHomebrew = false
    public var services: [BackgroundService] = []
    public var docker = DockerState.notInstalled
    public var containers: [DockerContainer] = []

    public init() {}

    public var isEmpty: Bool { services.isEmpty && containers.isEmpty }
}

/// Starts and stops Homebrew services and Docker containers. Never removes anything.
public struct LocalServices: Sendable {
    let brew: BrewClient
    /// Created for every operation, because Docker may start or stop at any time.
    let makeDocker: @Sendable () -> DockerClient

    public init() {
        brew = BrewClient()
        makeDocker = { DockerClient(homeDirectory: NSHomeDirectory()) }
    }

    /// A tool that fails does not hide what the other one found.
    public func list() async -> ServiceList {
        async let services = try? inBackground { try brew.services() }
        async let docker = try? inBackground { () -> (DockerState, [DockerContainer]) in
            let client = makeDocker()
            let state = client.state
            return (state, state == .running ? (try? client.containers()) ?? [] : [])
        }
        var list = ServiceList()
        list.hasHomebrew = brew.isInstalled
        list.services = await services ?? []
        if let (state, containers) = await docker {
            list.docker = state
            list.containers = containers
        }
        return list
    }

    public func perform(_ action: ServiceAction, on service: BackgroundService) async throws {
        try await inBackground { try brew.perform(action, on: service.name) }
    }

    public func perform(_ action: ServiceAction, on container: DockerContainer) async throws {
        try await inBackground { try makeDocker().perform(action, container: container.id) }
    }
}

/// Runs `brew services`, which starts programs for the current user only.
struct BrewClient: Sendable {
    let executable: String?
    var run: @Sendable (_ executable: String, _ arguments: [String], _ timeout: TimeInterval) throws -> String = {
        // Homebrew must not look for its own updates just because a page was opened.
        try CommandRunner.run($0, $1, environment: ["HOMEBREW_NO_AUTO_UPDATE": "1", "PATH": InstalledTool.searchPath], timeout: $2)
    }

    init(executable: String? = InstalledTool.path(of: "brew")) { self.executable = executable }

    var isInstalled: Bool { executable != nil }

    func services() throws -> [BackgroundService] {
        guard let executable else { return [] }
        return try Self.parse(Data(run(executable, ["services", "list", "--json"], 30).utf8))
    }

    static func parse(_ data: Data) throws -> [BackgroundService] {
        struct Row: Decodable {
            let name: String
            let status: String?
        }
        return try JSONDecoder().decode([Row].self, from: data).map { row in
            let state: BackgroundService.State = switch row.status {
            case "started", "scheduled": .running
            case "error": .failed
            default: .stopped
            }
            return BackgroundService(name: row.name, state: state)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func perform(_ action: ServiceAction, on name: String) throws {
        guard let executable else { throw TextToolError("Homebrew is not installed.") }
        // The name comes from Homebrew's own list. This keeps anything else from being read as an option.
        guard name.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9@._+-]*/) != nil else { throw TextToolError("This service has an unusual name.") }
        _ = try run(executable, ["services", action.rawValue, name], 120)
    }
}

extension DockerClient {
    func containers() throws -> [DockerContainer] {
        Self.parseContainers(try docker(["ps", "--all", "--format", "{{json .}}"], timeout: 30))
    }

    /// `stop` lets the program inside end by itself first, as Docker Desktop does.
    func perform(_ action: ServiceAction, container id: String) throws {
        guard id.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9_.-]*/) != nil else { throw DockerError.unreadable }
        _ = try docker([action.rawValue, id], timeout: 120)
    }

    static func parseContainers(_ output: String) -> [DockerContainer] {
        struct Row: Decodable {
            let ID, Names, Image, State, Status: String
            let Ports, Labels: String?
        }
        let decoder = JSONDecoder()
        return output.split(separator: "\n").compactMap { line -> DockerContainer? in
            guard let row = try? decoder.decode(Row.self, from: Data(line.utf8)) else { return nil }
            let ports = Set((row.Ports ?? "").matches(of: /:(\d+)->/).compactMap { Int($0.output.1) }).sorted()
            let project = (row.Labels ?? "").split(separator: ",").first { $0.hasPrefix("com.docker.compose.project=") }.map { String($0.dropFirst(27)) }
            return DockerContainer(id: row.ID, name: row.Names, image: row.Image, isRunning: row.State == "running", status: row.Status, ports: ports, project: project)
        }
        .sorted { ($0.project ?? "", $0.name) < ($1.project ?? "", $1.name) }
    }
}
