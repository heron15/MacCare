// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

private let me: uid_t = 501
private let policy = ProcessProtectionPolicy(currentUserID: me, ownPID: 999)

private func record(_ pid: pid_t, parent: pid_t = 1, user: uid_t = me, _ path: String, cpu: Double = 1) -> ProcessRecord {
    ProcessRecord(
        identity: ProcessIdentity(pid: pid, startTime: Int64(pid)), parentPID: parent, userID: user,
        path: path, cpuPercent: cpu, memory: 10
    )
}

struct ProcessParsingTests {
    @Test func parsesStatusLineWithSpacesInPath() throws {
        let row = try #require(ProcessStatusRow(line: " 5271  5267   501   5:46.87   2.4  73152 /Applications/My App.app/Contents/MacOS/My App"))
        #expect(row.pid == 5271 && row.parentPID == 5267 && row.userID == 501)
        #expect(row.cpuSeconds == 346.87)
        #expect(row.residentBytes == 73152 * 1024)
        #expect(row.command == "/Applications/My App.app/Contents/MacOS/My App")
        #expect(ProcessStatusRow(line: "not a process") == nil)
    }

    @Test func parsesLongCPUTimes() {
        #expect(ProcessStatusRow.seconds(from: "785:29.62") == 47_129.62)
        #expect(ProcessStatusRow.seconds(from: "1:00:01") == 3601)
        #expect(ProcessStatusRow.seconds(from: "2-00:00:01") == 172_801)
    }

    @Test func parsesArgumentsWithoutEnvironment() {
        let bytes: [UInt8] = [2, 0, 0, 0] + Array("/bin/node\0\0\0node\0dev\0SECRET=1\0".utf8)
        #expect(ProcessInspector.parseArguments(bytes[...]) == ["node", "dev"])
        #expect(ProcessInspector.parseArguments([]) == [])
    }

    @Test func cpuTicksSurviveCounterWrap() {
        let before = CPUTicks(user: .max - 9, system: 0, idle: 0, nice: 0)
        let after = CPUTicks(user: 40, system: 0, idle: 50, nice: 0)
        #expect(after.usage(since: before) == 0.5)
    }
}

struct DeveloperToolTests {
    @Test(arguments: [
        ("/opt/homebrew/bin/node", ["next-server (v15)"], DeveloperTool.nextJS),
        ("/opt/homebrew/bin/node", ["node", "/p/node_modules/.bin/vite"], .vite),
        ("/opt/homebrew/bin/node", ["node", "x.js"], .node),
        ("/x/Python.app/Contents/MacOS/Python", ["python", "manage.py", "runserver"], .django),
        ("/x/bin/java", ["java", "org.gradle.launcher.daemon.bootstrap.GradleDaemon"], .gradle),
        ("/private/var/folders/x/go-build12/b001/exe/main", ["main"], .go),
    ])
    func identifies(path: String, arguments: [String], expected: DeveloperTool) {
        #expect(DeveloperTool.identify(path: path, arguments: arguments) == expected)
    }

    @Test func ignoresOtherPrograms() {
        #expect(DeveloperTool.identify(path: "/bin/zsh", arguments: ["zsh"]) == nil)
    }
}

struct ProcessProtectionTests {
    @Test(arguments: [
        "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder",
        "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer",
        "/usr/libexec/linkd", "/usr/sbin/cfprefsd", "kernel_task",
    ])
    func protectsSystem(path: String) {
        #expect(policy.evaluate(pid: 50, userID: me, path: path).isProtected)
    }

    @Test func protectsOtherUsersItselfAndLaunchd() {
        #expect(policy.evaluate(pid: 50, userID: 0, path: "/opt/tool").isProtected)
        #expect(policy.evaluate(pid: 999, userID: me, path: "/opt/tool").isProtected)
        #expect(policy.evaluate(pid: 1, userID: me, path: "/opt/tool").isProtected)
    }

    @Test(arguments: [
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "/opt/homebrew/bin/node",
        "/System/Applications/Music.app/Contents/MacOS/Music",
        "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/Contents/MacOS/Safari",
    ])
    func allowsUserPrograms(path: String) {
        #expect(!policy.evaluate(pid: 50, userID: me, path: path).isProtected)
    }
}

struct ProcessGrouperTests {
    private let grouper = ProcessGrouper(policy: policy, homeDirectory: "/Users/me")

    @Test func groupsAppWithHelpers() throws {
        let groups = grouper.group([
            record(10, "/Applications/Web.app/Contents/MacOS/Web", cpu: 5),
            record(11, parent: 10, "/Applications/Web.app/Contents/Helpers/Web Helper.app/Contents/MacOS/Web Helper", cpu: 20),
        ], details: [:])
        let group = try #require(groups.first)
        #expect(groups.count == 1)
        #expect(group.name == "Web" && group.kind == .app && group.root.pid == 10)
        #expect(group.cpuPercent == 25 && group.memory == 20)
    }

    /// Stopping a Python server must never reach Xcode or an app that has its own Python.
    @Test func pythonFromXcodeIsNotXcode() throws {
        let xcode = "/Applications/Xcode.app"
        let python = xcode + "/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/Resources/Python.app/Contents/MacOS/Python"
        let server = record(31, python)
        let groups = grouper.group([record(30, xcode + "/Contents/MacOS/Xcode"), server], details: [
            server.identity: ProcessDetails(tool: .python, workingDirectory: "/Users/me/api", ports: [8000]),
        ])
        let group = try #require(groups.first { $0.root.pid == 31 })
        #expect(groups.count == 2)
        #expect(group.members.map(\.pid) == [31] && group.tool == .python && group.projectPath == "/Users/me/api")
        #expect(ProcessGrouper.owningApplication(of: python) == nil)
        #expect(ProcessGrouper.owningApplication(of: "/opt/x/Python.app/Contents/MacOS/Python") == nil)
        #expect(ProcessGrouper.owningApplication(of: "/Applications/Tool.app/Contents/Python.app/Contents/MacOS/Python") == "/Applications/Tool.app")
    }

    @Test func joinsServerToTheCommandThatStartedIt() throws {
        let npm = record(20, "/opt/homebrew/bin/node")
        let next = record(21, parent: 20, "/opt/homebrew/bin/node")
        let groups = grouper.group([npm, next, record(22, "/opt/homebrew/bin/node")], details: [
            npm.identity: ProcessDetails(tool: .node, workingDirectory: "/Users/me/shop"),
            next.identity: ProcessDetails(tool: .nextJS, workingDirectory: "/Users/me/shop", ports: [3000]),
            ProcessIdentity(pid: 22, startTime: 22): ProcessDetails(tool: .node, workingDirectory: "/Users/me"),
        ])
        let server = try #require(groups.first { $0.root.pid == 20 })
        #expect(groups.count == 2)
        #expect(server.name == "Next.js" && server.projectName == "shop" && server.ports == [3000])
        #expect(server.members.count == 2)
        #expect(groups.first { $0.root.pid == 22 }?.projectName == nil)
    }

    @Test func gradleDaemonsShareOneRow() throws {
        let daemons = [record(60, "/x/bin/java"), record(61, "/y/bin/java")]
        let details = Dictionary(uniqueKeysWithValues: daemons.map {
            ($0.identity, ProcessDetails(tool: .gradle, workingDirectory: "/Users/me/.gradle/daemon/8", ports: [5000]))
        })
        let groups = grouper.group(daemons, details: details)
        let gradle = try #require(groups.first)
        #expect(groups.count == 1)
        #expect(gradle.name == "Gradle" && gradle.kind == .developer && gradle.members.count == 2)
        #expect(gradle.ports.isEmpty && gradle.projectPath == nil)
    }

    @Test func separateBackgroundProgramsStaySeparate() {
        let groups = grouper.group([record(30, "/bin/zsh"), record(31, "/bin/zsh")], details: [:])
        #expect(groups.count == 2)
        #expect(groups.allSatisfy { $0.kind == .background })
    }
}

struct ProcessListTests {
    private let byCPU = [KeyPathComparator(\ProcessGroup.cpuPercent, order: .reverse)]

    /// Names are the pid. Root's processes are locked.
    private func groups(_ cpu: [pid_t: Double], locked: Set<pid_t> = []) -> [ProcessGroup] {
        ProcessGrouper(policy: policy, homeDirectory: "/Users/me")
            .group(cpu.sorted { $0.key < $1.key }.map { record($0, user: locked.contains($0) ? 0 : me, "/opt/tool\($0)", cpu: $1) }, details: [:])
    }

    private func pids(_ list: ProcessList) -> [pid_t] { list.rows.map(\.root.pid) }

    @Test func rowsStayWhileNumbersChange() {
        var list = ProcessList()
        list.sort(groups([1001: 5, 1002: 50, 1003: 20]), filter: ProcessFilter(), by: byCPU)
        #expect(pids(list) == [1002, 1003, 1001])
        let next = groups([1001: 90, 1002: 1, 1003: 20])
        list.update(next, filter: ProcessFilter(), by: byCPU)
        #expect(pids(list) == [1002, 1003, 1001])
        #expect(list.rows.map(\.cpuPercent) == [1, 20, 90])
        list.sort(next, filter: ProcessFilter(), by: byCPU)
        #expect(pids(list) == [1001, 1003, 1002])
    }

    @Test func endedRowsLeaveAndNewOnesGoToTheEnd() {
        var list = ProcessList()
        list.sort(groups([1001: 5, 1002: 50, 1003: 20]), filter: ProcessFilter(), by: byCPU)
        list.update(groups([1001: 5, 1002: 50, 1004: 70, 1005: 99]), filter: ProcessFilter(), by: byCPU)
        #expect(pids(list) == [1002, 1001, 1005, 1004])
    }

    @Test func firstReadingWithoutCPUDoesNotFixTheOrder() {
        var list = ProcessList()
        list.sort(groups([1001: 0, 1002: 0]), filter: ProcessFilter(), by: byCPU)
        list.update(groups([1001: 1, 1002: 9]), filter: ProcessFilter(), by: byCPU)
        #expect(pids(list) == [1002, 1001])
    }

    @Test func lockedOnesAreShownOnRequest() {
        let all = groups([1001: 5, 1002: 50, 1003: 20], locked: [1002])
        func shown(_ filter: ProcessFilter) -> [pid_t] {
            var list = ProcessList()
            list.sort(all, filter: filter, by: byCPU)
            return pids(list)
        }
        #expect(shown(ProcessFilter()) == [1003, 1001])
        #expect(shown(ProcessFilter(access: .locked)) == [1002])
        #expect(shown(ProcessFilter(access: .all)) == [1002, 1003, 1001])
        #expect(shown(ProcessFilter(access: .all, searchText: "TOOL1003")) == [1003])
        #expect(shown(ProcessFilter(kind: .app, access: .all)).isEmpty)
    }
}

/// Signals are recorded instead of sent, so these tests cannot stop a real process.
struct ProcessTerminatorTests {
    private final class Signals: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String] = []
        func add(_ pid: pid_t, _ signal: Int32) { lock.withLock { values.append("\(pid):\(signal)") } }
        var all: [String] { lock.withLock { values.sorted() } }
    }

    private let signals = Signals()

    private func makeSUT(startTime: @escaping @Sendable (pid_t) -> Int64?) -> ProcessTerminator {
        var sut = ProcessTerminator(policy: policy)
        sut.startTime = startTime
        sut.sendSignal = { [signals] in signals.add($0, $1); return 0 }
        sut.gracePeriod = .milliseconds(1)
        return sut
    }

    private func group(_ records: [ProcessRecord], tool: DeveloperTool? = nil) -> ProcessGroup {
        let details = Dictionary(uniqueKeysWithValues: records.map { ($0.identity, ProcessDetails(tool: tool)) })
        return ProcessGrouper(policy: policy, homeDirectory: "/Users/me").group(records, details: details)[0]
    }

    @Test func quitSignalsEveryMember() async throws {
        let target = group([record(40, "/opt/node"), record(41, parent: 40, "/opt/node")], tool: .node)
        let result = try await makeSUT { Int64($0) }.terminate(target, mode: .quit)
        #expect(result == .stillRunning)
        #expect(signals.all == ["40:\(SIGTERM)", "41:\(SIGTERM)"])
    }

    @Test func reusedPIDIsNeverSignalled() async throws {
        let result = try await makeSUT { _ in 12345 }.terminate(group([record(40, "/opt/tool")]), mode: .force)
        #expect(result == .stopped)
        #expect(signals.all.isEmpty)
    }

    @Test func protectedProcessIsRefused() async {
        let target = group([record(40, "/usr/libexec/linkd")])
        await #expect(throws: TerminationError.self) { try await makeSUT { Int64($0) }.terminate(target, mode: .quit) }
        #expect(signals.all.isEmpty)
    }

    @Test func databaseOnlyStopsCleanly() async throws {
        let target = group([record(40, "/opt/postgres"), record(41, parent: 40, "/opt/postgres")], tool: .postgres)
        let sut = makeSUT { Int64($0) }
        await #expect(throws: TerminationError.forceNotAllowed) { try await sut.terminate(target, mode: .force) }
        _ = try await sut.terminate(target, mode: .quit)
        #expect(signals.all == ["40:\(SIGTERM)"])
    }
}

struct HighUsageDetectorTests {
    @Test func alertsOnceAfterSustainedUse() {
        let grouper = ProcessGrouper(policy: policy, homeDirectory: "/Users/me")
        let busy = grouper.group([record(50, "/opt/tool", cpu: 120)], details: [:])
        let idle = grouper.group([record(50, "/opt/tool", cpu: 1)], details: [:])
        var sut = HighUsageDetector(cooldown: 1000)
        let start = Date(timeIntervalSince1970: 0)
        func update(_ groups: [ProcessGroup], at seconds: TimeInterval) -> Int {
            sut.update(groups, threshold: 80, duration: 60, now: start + seconds).count
        }
        #expect(update(busy, at: 0) == 0)
        #expect(update(idle, at: 30) == 0)
        #expect(update(busy, at: 40) == 0)
        #expect(update(busy, at: 70) == 0)
        #expect(update(busy, at: 100) == 1)
        #expect(update(busy, at: 110) == 0)
        #expect(update(busy, at: 1200) == 1)
    }
}

/// Reads this Mac's real state. Read-only.
struct LiveReadingTests {
    @Test func readsSystemAndProcesses() async throws {
        let system = await SystemSampler().sample()
        #expect(system.memory.used > 0 && system.memory.used <= system.memory.total)
        #expect(system.disk.total > system.disk.available && system.disk.available > 0)

        let groups = try await ProcessMonitor().sample()
        #expect(groups.count > 10)
        #expect(groups.contains { $0.members.contains { $0.pid == getpid() } })
        #expect(Set(groups.map(\.id)).count == groups.count)
    }
}
