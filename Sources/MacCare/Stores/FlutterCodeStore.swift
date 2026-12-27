// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// Assets, colors, packages and permissions of the Flutter app that is open in Projects.
/// Follows its files while one of these pages is visible, and keeps nothing afterwards.
@MainActor
@Observable
final class FlutterCodeStore {
    enum Page: String, CaseIterable, Identifiable {
        case run = "Run", assets = "Assets", colors = "Colors", packages = "Packages", permissions = "Permissions"

        var id: Self { self }
    }

    /// Stays when another project is chosen.
    var page = Page.run
    private(set) var code = FlutterCode()
    private(set) var packages: [ProjectDependency] = []
    /// Newest versions on pub.dev, by package. Empty until the user asks for them.
    private(set) var latest: [String: String] = [:]
    private(set) var isCheckingVersions = false
    /// Nil when the project has no Android part.
    private(set) var permissions: [AndroidPermission]?
    private(set) var hasLoaded = false
    private(set) var isWorking = false
    private(set) var problem: String?

    @ObservationIgnored private var reader: FlutterCodeReader?
    @ObservationIgnored let thumbnails = ThumbnailCache()

    var project: String? { reader?.project }

    /// Follows one app, so changes made in an editor show up by themselves.
    func watch(_ path: String) async {
        let reader = FlutterCodeReader(project: path)
        // The parsed code of a large app takes memory, so it goes with the page.
        defer { if self.reader === reader { reset(to: nil) } }
        while !Task.isCancelled {
            // The page of the last project can start late, when this one is already open. So the page that is still there
            // takes over in every round, and a cancelled one never does.
            if self.reader !== reader { reset(to: reader) }
            await refresh()
            try? await Task.sleep(for: .seconds(3), tolerance: .seconds(1))
        }
    }

    private func refresh() async {
        guard let reader else { return }
        async let packages = ProjectDependencies.read(reader.project)
        async let permissions = AndroidManifest(project: reader.project).permissions()
        let result: Result<FlutterCode?, any Error>
        do { result = .success(try await reader.read()) } catch { result = .failure(error) }
        let (newPackages, newPermissions) = await (packages, permissions)
        guard reader === self.reader else { return }
        switch result {
        case let .success(new): if let new, new != code { code = new }
        case let .failure(error): if !(error is CancellationError) { problem = error.localizedDescription }
        }
        // Unchanged values must not redraw the page.
        if newPackages != self.packages { self.packages = newPackages }
        if newPermissions != self.permissions { self.permissions = newPermissions }
        if !hasLoaded { hasLoaded = true }
    }

    private func reset(to reader: FlutterCodeReader?) {
        self.reader = reader
        code = FlutterCode()
        packages = []
        latest = [:]
        permissions = nil
        hasLoaded = false
        problem = nil
        thumbnails.removeAll()
    }

    // MARK: - Changes

    /// Does one change at a time and shows its result right away, without waiting for the next look at the files.
    @discardableResult
    private func change<T: Sendable>(_ work: (FlutterProjectEditor) async throws -> T) async -> T? {
        guard let reader, !isWorking else { return nil }
        isWorking = true
        defer { isWorking = false }
        problem = nil
        var result: T?
        do {
            result = try await work(FlutterProjectEditor(project: reader.project))
        } catch {
            if reader === self.reader { problem = error.localizedDescription }
        }
        await refresh()
        return result
    }

    private func report(_ change: AssetChange, _ message: String) {
        if !change.problems.isEmpty { problem = change.problems.joined(separator: "\n") }
        if !change.paths.isEmpty { Toast.shared.show(message) }
    }

    /// Class for new constants, also when the project has none yet.
    var assetHome: DartHome? { code.assetHome ?? project.map(FlutterProjectEditor.newAssetHome) }
    var colorHome: DartHome? { code.colorHome ?? project.map(FlutterProjectEditor.newColorHome) }

    /// True when at least one file was added.
    func add(_ assets: [NewAsset], to folder: String, withConstants: Bool, makesSmaller: Bool) async -> Bool {
        let home = withConstants ? assetHome : nil
        guard let result = await change({ try await $0.add(assets, to: folder, home: home, makesSmaller: makesSmaller) }) else { return false }
        report(result, result.constants.count == 1 ? "Added \(result.constants[0])" : "Added \(result.paths.count) \(result.paths.count == 1 ? "file" : "files")")
        return !result.paths.isEmpty
    }

    func remove(_ assets: [FlutterAsset]) async {
        let files = code.constantFiles
        guard let result = await change({ await $0.remove(assets, constantsIn: files) }) else { return }
        report(result, "Moved \(result.paths.count) \(result.paths.count == 1 ? "asset" : "assets") to the Trash, \(Format.disk(result.bytes))")
    }

    func removeMissing() async {
        let missing = code.missing
        if await change({ try await $0.remove(missing) }) != nil { Toast.shared.show("Removed \(missing.count) broken \(missing.count == 1 ? "path" : "paths") from the code") }
    }

    func rename(_ asset: FlutterAsset, to name: String) async {
        let files = code.constantFiles
        guard let result = await change({ try await $0.rename(asset, to: name, code: files) }) else { return }
        report(result, "Renamed to \(result.paths.first.map { ($0 as NSString).lastPathComponent } ?? name)")
    }

    func convertToWebP(_ asset: FlutterAsset) async {
        let files = code.constantFiles
        guard let result = await change({ try await $0.convertToWebP(asset, code: files) }) else { return }
        report(result, "\(Format.disk(result.bytes)) smaller")
    }

    func addToApp(_ folder: String) async {
        if await change({ try await $0.addToApp(folder) }) != nil { Toast.shared.show("\(folder)/ is now in pubspec.yaml") }
    }

    func addColor(_ value: UInt32, name: String) async -> Bool {
        guard let home = colorHome, let constant = await change({ try await $0.addColor(value, name: name, to: home) }) else { return false }
        Toast.shared.show("Added \(constant)")
        return true
    }

    func remove(_ colors: [FlutterColor]) async {
        if await change({ try await $0.remove(colors) }) != nil { Toast.shared.show("Removed \(colors.count) \(colors.count == 1 ? "color" : "colors") from the code") }
    }

    func setPermission(_ name: String, isOn: Bool) async {
        await change { try await AndroidManifest(project: $0.project).set(name, isOn: isOn) }
    }

    // MARK: - Packages

    /// In Terminal, so the user sees what Flutter says. The list follows by itself.
    func addPackage(_ name: String, forDevelopment: Bool) {
        guard let project, let command = ProjectDependencies.addCommand(name, forDevelopment: forDevelopment) else { return }
        Terminal.open(at: project, command: command)
    }

    func removePackage(_ name: String) {
        guard let project, let command = ProjectDependencies.removeCommand([name]) else { return }
        Terminal.open(at: project, command: command)
    }

    func checkVersions() async {
        guard let reader, !isCheckingVersions else { return }
        isCheckingVersions = true
        defer { isCheckingVersions = false }
        // Packages from Git or a folder are not on pub.dev, and their names are nobody's business.
        let found = await PubClient().packages(packages.filter { $0.version != nil }.map(\.name), withScore: false)
        guard reader === self.reader else { return }
        latest = Dictionary(found.lazy.filter { !$0.version.isEmpty }.map { ($0.name, $0.version) }, uniquingKeysWith: { first, _ in first })
        if latest.isEmpty { problem = "pub.dev did not answer. Check your internet connection." }
    }
}
