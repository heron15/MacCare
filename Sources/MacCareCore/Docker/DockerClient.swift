// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Runs Docker's command line tool against the Docker engine on this Mac.
struct DockerClient: Sendable {
    let executable: String?
    let socket: String?
    var run: @Sendable (_ executable: String, _ arguments: [String], _ timeout: TimeInterval) throws -> String = {
        try CommandRunner.run($0, $1, timeout: $2)
    }

    init(executable: String?, socket: String?) {
        self.executable = executable
        self.socket = socket
    }

    init(homeDirectory: String) {
        let manager = FileManager.default
        executable = [
            "/usr/local/bin/docker", "/opt/homebrew/bin/docker",
            "/Applications/Docker.app/Contents/Resources/bin/docker", homeDirectory + "/.orbstack/bin/docker",
        ].first(where: manager.isExecutableFile)
        socket = [homeDirectory + "/.docker/run/docker.sock", homeDirectory + "/.orbstack/run/docker.sock"]
            .first(where: manager.fileExists)
    }

    var state: DockerState {
        guard executable != nil else { return .notInstalled }
        // The socket can exist before the engine answers, or be left over after a crash.
        let version = try? docker(["version", "--format", "{{.Server.Version}}"], timeout: 10)
        return version == nil ? .stopped : .running
    }

    func usage() throws -> [DockerUsage] {
        try Self.parseUsage(docker(["system", "df", "--format", "{{json .}}"], timeout: 30))
    }

    func unusedImages() throws -> [DockerJunk] {
        try Self.parseUnusedImages(docker(["system", "df", "--verbose", "--format", "{{json .}}"], timeout: 30))
    }

    func pruneBuildCache() throws {
        // "default" is the builder of the given host. A different selected builder may be remote.
        _ = try docker(["builder", "prune", "--builder", "default", "--all", "--force"], timeout: 10 * 60)
    }

    /// Without `--force`, so Docker itself refuses when a container uses the image.
    func removeImage(_ reference: String) throws {
        _ = try docker(["image", "rm", reference], timeout: 5 * 60)
    }

    private func docker(_ arguments: [String], timeout: TimeInterval) throws -> String {
        guard let executable, let socket else { throw DockerError.notRunning }
        // The host is always given explicitly. Without it, Docker uses the selected context,
        // which may be a remote server that must never be cleaned from here.
        return try run(executable, ["--host", "unix://" + socket] + arguments, timeout)
    }
}

// MARK: - Parsing

extension DockerClient {
    private struct UsageRow: Decodable {
        let Kind, Count, Size, Reclaimable: String

        enum CodingKeys: String, CodingKey {
            case Kind = "Type", Count = "TotalCount", Size, Reclaimable
        }
    }

    private struct Details: Decodable {
        struct Image: Decodable {
            let ID, Repository, Tag, Containers, UniqueSize, CreatedSince: String
        }

        let Images: [Image]
    }

    static func parseUsage(_ output: String) throws -> [DockerUsage] {
        let decoder = JSONDecoder()
        let usage = output.split(separator: "\n").compactMap { line -> DockerUsage? in
            guard let row = try? decoder.decode(UsageRow.self, from: Data(line.utf8)),
                  let kind = DockerUsage.Kind(rawValue: row.Kind),
                  let count = Int(row.Count),
                  let size = parseSize(row.Size),
                  let reclaimable = parseSize(row.Reclaimable) else { return nil }
            return DockerUsage(kind: kind, count: count, size: size, reclaimable: reclaimable)
        }
        guard usage.count == DockerUsage.Kind.allCases.count else { throw DockerError.unreadable }
        return usage
    }

    /// Only images whose container count is exactly zero. An unknown count is treated as in use.
    static func parseUnusedImages(_ output: String) throws -> [DockerJunk] {
        guard let details = try? JSONDecoder().decode(Details.self, from: Data(output.utf8)) else {
            throw DockerError.unreadable
        }
        return details.Images.filter { $0.Containers == "0" }.map { image in
            let isNamed = image.Repository != "<none>" && image.Tag != "<none>"
            return .image(
                reference: isNamed ? "\(image.Repository):\(image.Tag)" : image.ID,
                size: parseSize(image.UniqueSize) ?? 0,
                age: image.CreatedSince
            )
        }
    }

    /// Parses sizes such as `1.5GB (50%)`.
    static func parseSize(_ text: String) -> Int64? {
        guard let size = text.split(separator: " ").first else { return nil }
        let number = size.prefix { $0.isNumber || $0 == "." }
        let units: [String: Double] = ["B": 1, "kB": 1e3, "KB": 1e3, "MB": 1e6, "GB": 1e9, "TB": 1e12]
        guard let value = Double(number), let unit = units[String(size.dropFirst(number.count))] else { return nil }
        return Int64((value * unit).rounded())
    }
}
