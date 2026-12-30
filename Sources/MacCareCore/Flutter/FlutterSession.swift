// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// An app started with `flutter run`, with hot reload. Talks to Flutter the way editors do, through its machine mode.
public final class FlutterSession: @unchecked Sendable {
    public enum Phase: Sendable, Equatable {
        case starting(String)
        case running
        /// With the reason when it was not the user who ended it.
        case ended(String?)
    }

    public struct Update: Sendable {
        public let lines: [LogLine]
        public let phase: Phase
        /// A reload or restart is under way.
        public let isReloading: Bool
        /// What the last reload said.
        public let note: String?
    }

    /// Lines that wait to be taken. Older ones make room.
    private static let waitingLines = 5000
    private static let secondsToStop = 6.0

    private let lock = NSLock()
    private let input = Pipe()
    private var waiting: [LogLine] = []
    private var phase = Phase.starting("Starting Flutter…")
    private var note: String?
    private var appID: String?
    private var nextLine = 0
    private var nextRequest = 1
    private var reloadRequest: Int?
    private var isRestart = false
    private var isStopping = false
    private var lastProblem: String?
    private var task: Task<Void, Never>?

    public convenience init(folder: String, target: FlutterTarget) {
        self.init(folder: folder, target: target) { try FlutterTool.find(for: folder) }
    }

    init(folder: String, target: FlutterTarget, tool: @escaping @Sendable () throws -> FlutterTool) {
        // Without this, writing to a Flutter that has quit would take the app down.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        task = Task.detached(priority: .userInitiated) { [weak self, input] in
            do {
                let tool = try tool()
                try Task.checkCancellation()
                let events = CommandStream.run(tool.executable, ["run", "--machine", "-d", target.id], environment: tool.environment, folder: folder, input: input)
                for await event in events {
                    switch event {
                    case let .line(text): self?.read(text)
                    case let .ended(status): self?.end(status: status)
                    }
                }
            } catch {
                self?.fail(error.localizedDescription)
            }
        }
    }

    deinit { task?.cancel() }

    /// Everything new since the last call.
    public func take() -> Update {
        lock.withLock {
            defer { waiting.removeAll(keepingCapacity: true) }
            return Update(lines: waiting, phase: phase, isReloading: reloadRequest != nil, note: note)
        }
    }

    /// Shows changed code in the running app. `restart` also starts the app from the beginning.
    public func reload(restart: Bool) {
        lock.withLock {
            guard phase == .running, reloadRequest == nil, let appID else { return }
            note = nil
            isRestart = restart
            reloadRequest = send("app.restart", ["appId": appID, "fullRestart": restart, "pause": false, "reason": "manual"])
        }
    }

    /// Closes the app on the device and ends Flutter.
    public func stop() {
        let canAsk = lock.withLock {
            isStopping = true
            guard let appID else { return false }
            _ = send("app.stop", ["appId": appID])
            return true
        }
        guard canAsk else { return cancel() }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.secondsToStop) { [weak self] in self?.cancel() }
    }

    private func cancel() {
        task?.cancel()
        lock.withLock { if !hasEnded { phase = .ended(nil) } }
    }

    // MARK: - Messages

    private var hasEnded: Bool { if case .ended = phase { true } else { false } }

    /// Only called with the lock.
    private func send(_ method: String, _ parameters: [String: Any]) -> Int {
        defer { nextRequest += 1 }
        if let data = try? JSONSerialization.data(withJSONObject: [["id": nextRequest, "method": method, "params": parameters]]) {
            try? input.fileHandleForWriting.write(contentsOf: data + Data("\n".utf8))
        }
        return nextRequest
    }

    /// Messages are one line of JSON in brackets. Everything else is text from Gradle, Xcode or Flutter.
    func read(_ line: String) {
        guard line.hasPrefix("[{"), let list = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [[String: Any]], let message = list.first else {
            return lock.withLock { add(line) }
        }
        let parameters = message["params"] as? [String: Any] ?? [:]
        lock.withLock {
            if let id = message["id"] as? Int { return answer(id, message) }
            switch message["event"] as? String {
            case "app.start": appID = parameters["appId"] as? String
            case "app.started": if !hasEnded { phase = .running }
            case "app.progress":
                if let text = parameters["message"] as? String, case .starting = phase { phase = .starting(text) }
            case "app.log": add(parameters["log"] as? String ?? "", isError: parameters["error"] as? Bool == true)
            case "app.warning": add(parameters["warning"] as? String ?? "", level: .warning)
            case "app.stop": if let error = parameters["error"] as? String { add(error, isError: true) }
            case "daemon.logMessage", "daemon.showMessage":
                let level = parameters["level"] as? String
                if level != "trace" { add(parameters["message"] as? String ?? "", level: level == "warning" ? .warning : level == "error" ? .error : .info) }
            default: break
            }
        }
    }

    private func answer(_ id: Int, _ message: [String: Any]) {
        guard id == reloadRequest else { return }
        reloadRequest = nil
        let result = message["result"] as? [String: Any]
        let text = (message["error"] as? String) ?? (result?["message"] as? String) ?? ""
        let hasFailed = message["error"] != nil || (result?["code"] as? Int ?? 0) != 0
        note = hasFailed ? "Not reloaded: " + (text.isEmpty ? "see the log." : text) : (text.isEmpty ? (isRestart ? "Restarted" : "Reloaded") : text)
    }

    private func add(_ text: String, isError: Bool = false, level: LogLevel? = nil) {
        let level = isError ? .error : level ?? .info
        for line in text.split(whereSeparator: \.isNewline) {
            if level == .error || line.localizedCaseInsensitiveContains("error") { lastProblem = String(line.prefix(300)) }
            waiting.append(LogLine(id: nextLine, text: String(line), level: level))
            nextLine += 1
        }
        if waiting.count > Self.waitingLines { waiting.removeFirst(waiting.count - Self.waitingLines) }
    }

    private func end(status: Int32) {
        lock.withLock {
            reloadRequest = nil
            guard !hasEnded else { return }
            let wasRunning = phase == .running
            phase = .ended(isStopping ? nil : wasRunning ? "The app was closed or the device is gone." : lastProblem ?? "Flutter stopped with exit code \(status). See the log.")
        }
    }

    private func fail(_ reason: String) {
        lock.withLock { if !hasEnded { phase = .ended(isStopping ? nil : reason) } }
    }
}
