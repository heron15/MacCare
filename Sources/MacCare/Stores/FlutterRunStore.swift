// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// The Flutter app that runs from Projects. Goes on when the page is closed, until it is stopped or MacCare quits.
@MainActor
@Observable
final class FlutterRunStore {
    private static let capacity = 5000
    private static let screenPreference = Preference(key: "flutter.showScreen", defaultValue: true)

    /// Folder of the app that runs, or ran last.
    private(set) var folder: String?
    private(set) var target: FlutterTarget?
    private(set) var phase = FlutterSession.Phase.ended(nil)
    private(set) var isReloading = false
    private(set) var note: String?
    private(set) var lines: [LogLine] = []
    /// Goes up when `lines` is a different list and not just a longer one.
    private(set) var generation = 0
    /// Opens the screen of a phone when the app starts on it.
    var showsScreen: Bool { didSet { Self.screenPreference.save(showsScreen) } }

    @ObservationIgnored private let devices: DevicesStore
    @ObservationIgnored private var session: FlutterSession?
    @ObservationIgnored private var reading: Task<Void, Never>?

    init(devices: DevicesStore) {
        self.devices = devices
        showsScreen = Self.screenPreference.load()
    }

    var isActive: Bool { session != nil }
    var name: String { folder.map { ($0 as NSString).lastPathComponent } ?? "" }
    /// The device, when it is an Android one whose screen can be shown.
    var screenDevice: Device? {
        guard devices.service.canMirror, let target else { return nil }
        return devices.list.devices.first { $0.isAndroid && FlutterTarget(device: $0)?.id == target.id }
    }

    func start(_ folder: String, on target: FlutterTarget) {
        guard session == nil else { return }
        self.folder = folder
        self.target = target
        phase = .starting("Starting Flutter…")
        note = nil
        clear()
        let session = FlutterSession(folder: folder, target: target)
        self.session = session
        reading = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.show(session.take())
                if case .ended = self.phase {
                    self.session = nil
                    return
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    func reload(restart: Bool) { session?.reload(restart: restart) }
    func stop() { session?.stop() }

    func showScreen(onlyOnce: Bool = false) async {
        if let device = screenDevice { await devices.mirror(device, onlyOnce: onlyOnce) }
    }

    func clear() {
        lines = []
        generation += 1
    }

    /// Removes the panel of an app that ended.
    func close() {
        guard session == nil else { return }
        folder = nil
        clear()
    }

    private func show(_ update: FlutterSession.Update) {
        if !update.lines.isEmpty {
            lines += update.lines
            if lines.count > Self.capacity + 1000 { lines.removeFirst(lines.count - Self.capacity) }
        }
        if update.isReloading != isReloading { isReloading = update.isReloading }
        if update.note != note { note = update.note }
        guard update.phase != phase else { return }
        phase = update.phase
        // Only a phone. An emulator already has a window.
        if phase == .running, showsScreen, screenDevice?.kind == .phone { Task { await showScreen(onlyOnce: true) } }
    }
}
