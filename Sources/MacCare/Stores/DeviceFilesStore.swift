// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// The shared storage of one Android device, while its window is open.
@MainActor
@Observable
final class DeviceFilesStore {
    private(set) var folder = DeviceStorage.root
    private(set) var files: [DeviceFile] = []
    private(set) var isLoading = false
    private(set) var problem: String?
    /// What is being copied right now, for the progress line.
    private(set) var activity: String?

    @ObservationIgnored private let service: DeviceService
    @ObservationIgnored private var device: Device?

    init(service: DeviceService) { self.service = service }

    var canGoUp: Bool { DeviceStorage.parent(of: folder) != nil }
    var isBusy: Bool { isLoading || activity != nil }

    func open(_ device: Device) async {
        self.device = device
        files = []
        await show(DeviceStorage.root)
    }

    func close() {
        device = nil
        files = []
        problem = nil
    }

    func open(_ file: DeviceFile) async {
        if file.isFolder { await show(DeviceStorage.path(of: file.name, in: folder)) }
    }

    func goUp() async {
        if let parent = DeviceStorage.parent(of: folder) { await show(parent) }
    }

    func reload() async { await show(folder) }

    /// Copies files of this Mac into the folder that is open.
    func send(_ urls: [URL]) async {
        guard let device, activity == nil else { return }
        problem = nil
        for (index, url) in urls.enumerated() {
            activity = "Copying \(url.lastPathComponent) to the device (\(index + 1) of \(urls.count))…"
            do { try await service.send(url, to: folder, on: device) } catch {
                problem = error.localizedDescription
                break
            }
        }
        activity = nil
        await reload()
    }

    /// Copies a file or folder of the device into the Downloads folder of this Mac.
    func save(_ file: DeviceFile) async {
        guard let device, activity == nil else { return }
        problem = nil
        activity = "Copying \(file.name) to this Mac…"
        defer { activity = nil }
        do {
            let saved = try await service.save(DeviceStorage.path(of: file.name, in: folder), from: device, to: URL.downloadsDirectory)
            Toast.shared.show("Saved in Downloads", file: saved)
        } catch {
            problem = error.localizedDescription
        }
    }

    private func show(_ path: String) async {
        guard let device, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let found = try await service.files(in: path, on: device)
            guard device == self.device else { return }
            (folder, files, problem) = (path, found, nil)
        } catch {
            problem = error.localizedDescription
        }
    }
}
