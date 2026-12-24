// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

/// Docker commands are recorded, never run.
struct DockerTests {
    private final class FakeDocker: @unchecked Sendable {
        private let lock = NSLock()
        private var commands: [[String]] = []
        private var imageContainers = "0"

        func markImageUsed() { lock.withLock { imageContainers = "1" } }
        var all: [[String]] { lock.withLock { commands } }
        /// Commands that change something.
        var changes: [[String]] { all.map { Array($0.dropFirst(2)) }.filter { !["system", "version"].contains($0[0]) } }

        func run(_ arguments: [String]) -> String {
            lock.withLock {
                commands.append(arguments)
                guard arguments.contains("df") else { return "29.0" }
                return arguments.contains("--verbose") ? details : usage
            }
        }

        private let usage = """
        {"Active":"1","Reclaimable":"1.5GB (60%)","Size":"2.5GB","TotalCount":"3","Type":"Images"}
        {"Active":"0","Reclaimable":"900MB (100%)","Size":"900MB","TotalCount":"2","Type":"Containers"}
        {"Active":"0","Reclaimable":"3GB (100%)","Size":"3GB","TotalCount":"2","Type":"Local Volumes"}
        {"Active":"0","Reclaimable":"250.5MB","Size":"300MB","TotalCount":"9","Type":"Build Cache"}
        """

        private var details: String {
            """
            {"Images":[
            {"ID":"sha256:a","Repository":"old","Tag":"1","Containers":"\(imageContainers)","UniqueSize":"1GB","CreatedSince":"8 days ago"},
            {"ID":"sha256:b","Repository":"<none>","Tag":"<none>","Containers":"0","UniqueSize":"5MB","CreatedSince":"8 days ago"},
            {"ID":"sha256:c","Repository":"used","Tag":"1","Containers":"2","UniqueSize":"1GB","CreatedSince":"8 days ago"},
            {"ID":"sha256:d","Repository":"unknown","Tag":"1","Containers":"N/A","UniqueSize":"1GB","CreatedSince":"8 days ago"}
            ],"Containers":[],"Volumes":[],"BuildCache":[]}
            """
        }
    }

    private let docker = FakeDocker()

    private func makeService(executable: String? = "/docker", socket: String? = "/local.sock") -> DockerService {
        DockerService { [docker] in
            var client = DockerClient(executable: executable, socket: socket)
            client.run = { _, arguments, _ in docker.run(arguments) }
            return client
        }
    }

    @Test func parsesSizes() {
        #expect(DockerClient.parseSize("1.5GB (60%)") == 1_500_000_000)
        #expect(DockerClient.parseSize("12kB") == 12_000)
        #expect(DockerClient.parseSize("0B (0%)") == 0)
        #expect(DockerClient.parseSize("unknown") == nil)
    }

    @Test func unexpectedOutputIsAnErrorNotEmpty() {
        #expect(throws: DockerError.unreadable) { try DockerClient.parseUsage("oops") }
        #expect(throws: DockerError.unreadable) { try DockerClient.parseUnusedImages("oops") }
    }

    @Test func reportsState() async {
        #expect(await makeService(executable: nil).state() == .notInstalled)
        #expect(await makeService(socket: nil).state() == .stopped)
        #expect(await makeService().state() == .running)
    }

    @Test func listsOnlyBuildCacheAndImagesKnownToBeUnused() async throws {
        let report = try await makeService().scan()
        #expect(report.junk.map(\.id) == ["build-cache", "image:old:1", "image:sha256:b"])
        #expect(report.junk.first?.size == 250_500_000)
        #expect(docker.changes.isEmpty)
    }

    @Test func removesOnlyWhatWasAskedAndOnlyOnThisMac() async throws {
        let service = makeService()
        let result = await service.remove(try await service.scan().junk)
        #expect(result.failures.isEmpty && result.removedPaths.count == 3)
        #expect(docker.changes == [
            ["builder", "prune", "--builder", "default", "--all", "--force"],
            ["image", "rm", "old:1"],
            ["image", "rm", "sha256:b"],
        ])
        #expect(docker.all.allSatisfy { $0.starts(with: ["--host", "unix:///local.sock"]) })
    }

    @Test func imageThatCameIntoUseIsKept() async throws {
        let service = makeService()
        let image = try #require(try await service.scan().junk.first { $0.id == "image:old:1" })
        docker.markImageUsed()
        let result = await service.remove([image])
        #expect(result.failures.count == 1 && result.removedPaths.isEmpty)
        #expect(docker.changes.isEmpty)
    }
}
