// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// The log of one device, while its window is open. Keeps only the newest lines, in memory.
@MainActor
@Observable
final class DeviceLogStore {
    /// More lines than anyone reads, and little enough to stay fast.
    static let capacity = 5000

    /// Lines that pass the filters, oldest first.
    private(set) var shown: [LogLine] = []
    /// Goes up when `shown` is a different list and not just a longer one.
    private(set) var generation = 0
    /// Why the log stopped, or that the app is not running.
    private(set) var note: String?
    private(set) var isRunning = false
    var isPaused = false { didSet { if oldValue, !isPaused { filter() } } }
    var search = "" { didSet { if search != oldValue { filter() } } }
    var minimumLevel = LogLevel.verbose { didSet { if minimumLevel != oldValue { filter() } } }
    /// Nil shows every program on the device.
    var app: DeviceApp? { didSet { if app != oldValue { restart() } } }

    @ObservationIgnored private let service: DeviceService
    @ObservationIgnored private var device: Device?
    @ObservationIgnored private var all: [LogLine] = []
    @ObservationIgnored private var log: DeviceLog?
    @ObservationIgnored private var reading: Task<Void, Never>?

    init(service: DeviceService) { self.service = service }

    /// A simulator runs many programs that write all the time, so its log starts with one app.
    func open(_ device: Device, apps: [DeviceApp]) {
        close()
        self.device = device
        app = device.isAndroid ? nil : apps.first
        if log == nil { restart() }
    }

    /// Ends the tool that reads the log and frees the lines.
    func close() {
        stop()
        device = nil
        all = []
        shown = []
        generation += 1
        note = nil
        search = ""
        isPaused = false
    }

    func clear() {
        all = []
        shown = []
        generation += 1
    }

    var text: String { shown.map(\.text).joined(separator: "\n") }

    private func restart() {
        guard let device else { return }
        stop()
        clear()
        note = nil
        let log = service.log(of: device, app: app)
        self.log = log
        isRunning = true
        reading = Task { [weak self] in
            // A few times a second is smooth for the eye and cheap for the Mac, however much the device writes.
            while !Task.isCancelled {
                guard let self else { return }
                let (lines, ended) = log.take()
                self.add(lines)
                if let ended {
                    self.note = ended
                    self.isRunning = false
                    return
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func stop() {
        reading?.cancel()
        reading = nil
        log?.stop()
        log = nil
        isRunning = false
    }

    private func add(_ lines: [LogLine]) {
        guard !lines.isEmpty else { return }
        all += lines
        // Trimmed in steps of a thousand, which is cheaper than line by line.
        if all.count > Self.capacity + 1000 { all.removeFirst(all.count - Self.capacity) }
        guard !isPaused else { return }
        let fitting = lines.filter(passes)
        guard !fitting.isEmpty else { return }
        shown += fitting
        if shown.count > Self.capacity + 1000 { shown.removeFirst(shown.count - Self.capacity) }
    }

    private func filter() {
        guard !isPaused else { return }
        shown = all.filter(passes)
        generation += 1
    }

    private func passes(_ line: LogLine) -> Bool {
        line.level >= minimumLevel && (search.isEmpty || line.text.localizedCaseInsensitiveContains(search))
    }
}
