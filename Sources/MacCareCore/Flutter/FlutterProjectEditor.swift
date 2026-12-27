// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A file on its way into a project.
public struct NewAsset: Sendable {
    public enum Content: Sendable {
        case file(URL)
        case data(Data)
    }

    public var content: Content
    /// Without the extension. Written as `snake_case` in the project.
    public var name: String
    public var fileExtension: String

    public init(content: Content, name: String, fileExtension: String) {
        (self.content, self.name, self.fileExtension) = (content, name, fileExtension)
    }

    public var kind: FlutterAsset.Kind { FlutterAsset.Kind(path: "\(name).\(fileExtension)") }

    public init(file: URL) {
        self.init(content: .file(file), name: file.deletingPathExtension().lastPathComponent, fileExtension: file.pathExtension)
    }
}

/// What a change did to the project.
public struct AssetChange: Sendable, Equatable {
    /// Assets that were added, renamed or removed, as the code names them.
    public internal(set) var paths: [String] = []
    /// New constants, such as `AssetsPath.home`.
    public internal(set) var constants: [String] = []
    public internal(set) var bytes: Int64 = 0
    /// Things that could not be done, in words for the user.
    public internal(set) var problems: [String] = []
}

/// Changes the assets and colors of one Flutter project, and the code and `pubspec.yaml` that belong to them.
/// Every file is read again right before it is changed. Removed assets go to the Trash.
public struct FlutterProjectEditor: Sendable {
    public let project: String
    var moveToTrash: @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    var converter = ImageConverter()

    public init(project: String) { self.project = project }

    // MARK: - Adding

    /// `home` nil adds no constants. A class that does not exist yet is created.
    public func add(_ assets: [NewAsset], to folder: String, home: DartHome?, makesSmaller: Bool = false) async throws -> AssetChange {
        try await inBackground {
            try checkFolder(folder)
            var change = AssetChange()
            for asset in assets {
                do {
                    let path = try write(asset, to: folder, makesSmaller: makesSmaller)
                    // A larger version of a picture shares the constant of the picture.
                    guard FlutterCodeAnalyzer.mainPath(of: path) == path else {
                        change.paths.append(path)
                        continue
                    }
                    change.paths.append(path)
                    if let home, let name = try addConstant(for: path, to: home) { change.constants.append("\(home.className).\(name)") }
                } catch {
                    change.problems.append("\(asset.name): \(error.localizedDescription)")
                }
            }
            if !change.paths.isEmpty, try !bundle(folder + "/") { change.problems.append("Add \(folder)/ to the assets in pubspec.yaml by hand.") }
            return change
        }
    }

    /// Where constants go in a project that has none yet.
    public static func newAssetHome(in project: String) -> DartHome { newHome("assets_path.dart", className: "AssetsPath", in: project) }
    public static func newColorHome(in project: String) -> DartHome { newHome("app_colors.dart", className: "AppColors", in: project) }

    private static func newHome(_ name: String, className: String, in project: String) -> DartHome {
        let folder = ["lib/app", "lib/core/constants", "lib/core"].first { isFolder(project + "/" + $0) } ?? "lib"
        return DartHome(file: "\(folder)/\(name)", className: className)
    }

    private func write(_ asset: NewAsset, to folder: String, makesSmaller: Bool) throws -> String {
        var data: Data
        switch asset.content {
        case let .file(url):
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { throw TextToolError("This is not a single file.") }
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        case let .data(content): data = content
        }
        var fileExtension = asset.fileExtension.lowercased()
        guard fileExtension.wholeMatch(of: /[a-z0-9]{1,10}/) != nil else { throw TextToolError("The file has no usable extension.") }
        if makesSmaller, let smaller = webP(data, fileExtension: fileExtension) { (data, fileExtension) = (smaller, "webp") }

        var name = asset.name
        var target = folder
        // Design tools export larger versions as `logo@2x.png`. Flutter wants them in a folder of their own.
        if let match = asset.name.wholeMatch(of: /(.+)@([234])x/) {
            name = String(match.output.1)
            if exists("\(folder)/\(DartName.snakeCase(name)).\(fileExtension)") { target += "/\(match.output.2).0x" }
        }
        let base = DartName.snakeCase(name)
        guard !base.isEmpty else { throw TextToolError("Give it a name with letters from a to z.") }
        try FileManager.default.createDirectory(atPath: project + "/" + target, withIntermediateDirectories: true)
        try checkPlace(target)
        for number in 1...999 {
            let path = "\(target)/\(base)\(number == 1 ? "" : "_\(number)").\(fileExtension)"
            do {
                try data.write(to: url(path), options: .withoutOverwriting)
                return path
            } catch CocoaError.fileWriteFileExists { continue }
        }
        throw TextToolError("There are too many files with this name.")
    }

    private func addConstant(for path: String, to home: DartHome) throws -> String? {
        try createIfMissing(home)
        let name = DartName.camelCase((path.lastPathComponent as NSString).deletingPathExtension)
        var result: String?
        try edit(home.file) { result = $0.addAsset(path, name: name, to: home.className) }
        return result
    }

    private func createIfMissing(_ home: DartHome) throws {
        guard !exists(home.file) else { return }
        try FileManager.default.createDirectory(at: url(home.file).deletingLastPathComponent(), withIntermediateDirectories: true)
        let isColor = home.className == "AppColors"
        let text = (isColor ? "import 'package:flutter/material.dart';\n\n" : "") + "class \(home.className) {\n  const \(home.className)._();\n}\n"
        try Data(text.utf8).write(to: url(home.file), options: .withoutOverwriting)
    }

    /// Puts a folder or file on the list in `pubspec.yaml`, so Flutter takes it into the app.
    @discardableResult
    private func bundle(_ path: String) throws -> Bool {
        let file = url("pubspec.yaml")
        let old = try String(contentsOf: file, encoding: .utf8)
        var list = PubspecAssets(old)
        guard list.add(path) else { return false }
        if list.text != old { try Data(list.text.utf8).write(to: file, options: .atomic) }
        return true
    }

    public func addToApp(_ folder: String) async throws {
        try await inBackground {
            try checkFolder(folder)
            guard try bundle(folder + "/") else { throw TextToolError("Add \(folder)/ to the assets in pubspec.yaml by hand.") }
        }
    }

    // MARK: - Removing

    /// Moves the files to the Trash and takes their constants out of the code. `code` says where those are.
    public func remove(_ assets: [FlutterAsset], constantsIn files: Set<String>) async -> AssetChange {
        await Task.detached(priority: .userInitiated) {
            var change = AssetChange()
            for asset in assets {
                do {
                    for file in asset.files {
                        try checkFile(file)
                        try moveToTrash(url(file))
                    }
                    change.paths.append(asset.path)
                    change.bytes += asset.size
                } catch {
                    change.problems.append("\(asset.path): \(error.localizedDescription)")
                }
            }
            let removed = assets.filter { change.paths.contains($0.path) }
            do {
                // All constants of a file in one go, so it is written once.
                try removeConstants(Set(removed.flatMap(\.constants)), from: files)
                let file = url("pubspec.yaml")
                let old = try String(contentsOf: file, encoding: .utf8)
                var list = PubspecAssets(old)
                removed.forEach { list.remove(file: $0.path) }
                if list.text != old { try Data(list.text.utf8).write(to: file, options: .atomic) }
            } catch {
                change.problems.append("The code could not be changed: \(error.localizedDescription)")
            }
            return change
        }.value
    }

    /// Takes constants out of the code whose files are gone.
    public func remove(_ missing: [MissingAsset]) async throws {
        try await inBackground {
            for (file, entries) in Dictionary(grouping: missing, by: \.file) {
                // The file can have come back in the meantime.
                try removeConstants(Set(entries.filter { !exists($0.path) }.map(\.constant)), from: [file])
            }
        }
    }

    private func removeConstants(_ names: Set<String>, from files: Set<String>) throws {
        guard !names.isEmpty else { return }
        for file in files { try edit(file) { editor in names.sorted().forEach { editor.remove($0) } } }
    }

    // MARK: - Renaming and converting

    /// Gives the files another name and changes the code that uses them.
    public func rename(_ asset: FlutterAsset, to name: String, code: Set<String>) async throws -> AssetChange {
        try await inBackground {
            let base = DartName.snakeCase(name)
            guard !base.isEmpty else { throw TextToolError("Give it a name with letters from a to z.") }
            let new = "\(asset.folder)/\(base).\((asset.name as NSString).pathExtension)"
            guard new != asset.path else { return AssetChange() }
            try checkCanChangePath(of: asset)
            let moves = try asset.files.map { file in
                try checkFile(file)
                let target = file.deletingLastPathComponent + "/" + new.lastPathComponent
                // The disk of a Mac sees no difference between `Logo.png` and `logo.png`.
                guard !exists(target) || target.lowercased() == file.lowercased() else { throw TextToolError("There is already a file named \(new.lastPathComponent).") }
                return (file, target)
            }
            for (file, target) in moves { try FileManager.default.moveItem(at: url(file), to: url(target)) }
            return try changePath(of: asset, to: new, code: code)
        }
    }

    /// Writes a picture as WebP, which is much smaller, and changes the code to use it. The old file goes to the Trash.
    public func convertToWebP(_ asset: FlutterAsset, code: Set<String>) async throws -> AssetChange {
        try await inBackground {
            // Tools that create app icons and splash screens want PNG.
            if let file = asset.places.first(where: { $0.hasSuffix(".yaml") || $0.hasSuffix(".yml") }) { throw TextToolError("\(file) uses \(asset.name). App icons and splash screens must stay PNG.") }
            try checkCanChangePath(of: asset)
            let new = (asset.path as NSString).deletingPathExtension + ".webp"
            var results: [(file: String, target: String, data: Data)] = []
            for file in asset.files {
                try checkFile(file)
                let target = (file as NSString).deletingPathExtension + ".webp"
                guard !exists(target) else { throw TextToolError("There is already a file named \(target.lastPathComponent).") }
                guard let data = webP(try Data(contentsOf: url(file)), fileExtension: (file as NSString).pathExtension.lowercased()) else {
                    throw TextToolError("\(asset.name) would not get smaller.")
                }
                results.append((file, target, data))
            }
            for result in results { try result.data.write(to: url(result.target), options: .withoutOverwriting) }
            for result in results { try moveToTrash(url(result.file)) }
            var change = try changePath(of: asset, to: new, code: code)
            change.bytes = asset.size - results.reduce(0) { $0 + Int64($1.data.count) }
            return change
        }
    }

    /// Nil when it cannot be converted or would not get smaller.
    private func webP(_ data: Data, fileExtension: String) -> Data? {
        guard ["png", "jpg", "jpeg", "heic", "bmp"].contains(fileExtension) else { return nil }
        guard let smaller = try? autoreleasepool(invoking: { try converter.webPData(from: data, quality: 0.85) }), smaller.count < data.count else { return nil }
        return smaller
    }

    /// Only a path that the code writes out in full can be changed for sure.
    private func checkCanChangePath(of asset: FlutterAsset) throws {
        guard asset.usage != .possible else {
            throw TextToolError("The code puts the path of \(asset.name) together while the app runs, so changing the name could break it.")
        }
        let members = Set(asset.constants.map(DartFacts.key))
        let names = Set(asset.constants.map { String($0.split(separator: ".").last ?? "") })
        for place in asset.places {
            let data = try Data(contentsOf: url(place))
            let isClear: Bool
            if place.hasSuffix(".dart") {
                let facts = DartFacts([UInt8](data))
                isClear = !facts.members.isDisjoint(with: members) || !facts.ownUses.isDisjoint(with: names) || facts.strings.contains([.text(asset.path)])
                    || facts.strings.contains { $0.contains { part in asset.constants.contains { part == .name($0) } } }
            } else {
                isClear = String(decoding: data, as: UTF8.self).contains(asset.path)
            }
            guard isClear else { throw TextToolError("\(place) names only a part of the path, so it must be changed by hand.") }
        }
    }

    private func changePath(of asset: FlutterAsset, to new: String, code: Set<String>) throws -> AssetChange {
        var change = AssetChange()
        change.paths = [new]
        let oldName = DartName.camelCase((asset.name as NSString).deletingPathExtension)
        let newName = DartName.camelCase((new.lastPathComponent as NSString).deletingPathExtension)
        var renames: [(className: String, new: String)] = []
        for file in code {
            try edit(file) { editor in
                editor.replaceFileName(of: asset.path, with: new)
                // A name the user chose freely stays.
                for constant in editor.constants where asset.constants.contains(constant.fullName) && constant.name == oldName && newName != oldName {
                    let isTaken = editor.constants.contains { $0.className == constant.className && $0.name == newName }
                    if !isTaken, DartName.isValid(newName) { renames.append((constant.className, newName)) }
                }
            }
        }
        for place in code.union(asset.places) {
            if place.hasSuffix(".dart") {
                try edit(place) { editor in
                    editor.replaceText(asset.path, with: new)
                    for rename in renames { editor.renameConstant(rename.className, from: oldName, to: rename.new) }
                }
            } else {
                try replacePath(asset.path, with: new, in: place)
            }
        }
        // The list can name the single file.
        try replacePath(asset.path, with: new, in: "pubspec.yaml")
        change.constants = renames.map { "\($0.className).\($0.new)" }
        return change
    }

    private func replacePath(_ old: String, with new: String, in file: String) throws {
        let text = try String(contentsOf: url(file), encoding: .utf8)
        let pattern = "(?<![A-Za-z0-9_./-])" + NSRegularExpression.escapedPattern(for: old) + "(?![A-Za-z0-9_/-])"
        let changed = text.replacingOccurrences(of: pattern, with: NSRegularExpression.escapedTemplate(for: new), options: .regularExpression)
        if changed != text { try Data(changed.utf8).write(to: url(file), options: .atomic) }
    }

    // MARK: - Colors

    /// Returns the full name of the new constant.
    public func addColor(_ value: UInt32, name: String, to home: DartHome) async throws -> String {
        try await inBackground {
            let name = DartName.camelCase(name)
            try createIfMissing(home)
            var result: String?
            try edit(home.file) { result = $0.addColor(value, name: name, to: home.className) }
            guard let result else { throw TextToolError("\(home.className) was not found in \(home.file).") }
            return "\(home.className).\(result)"
        }
    }

    public func remove(_ colors: [FlutterColor]) async throws {
        try await inBackground {
            for (file, entries) in Dictionary(grouping: colors, by: \.file) { try removeConstants(Set(entries.map(\.constant)), from: [file]) }
        }
    }

    // MARK: - Files

    private func url(_ path: String) -> URL { URL(fileURLWithPath: project + "/" + path) }
    private func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: project + "/" + path) }

    private static func isFolder(_ path: String) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
    }

    /// Writes the file only when something changed.
    private func edit(_ file: String, _ change: (inout DartEditor) -> Void) throws {
        guard file.hasSuffix(".dart") else { throw DeletionError.notCovered }
        try checkFile(file)
        let old = [UInt8](try Data(contentsOf: url(file)))
        var editor = DartEditor(old)
        change(&editor)
        if editor.bytes != old { try Data(editor.bytes).write(to: url(file), options: .atomic) }
    }

    /// A folder for assets, written the plain way.
    private func checkFolder(_ folder: String) throws {
        let parts = folder.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.allSatisfy({ $0.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.\- ]*/) != nil }), let first = parts.first,
              !["lib", "android", "ios", "macos", "windows", "linux", "web", "build", "test"].contains(first) else {
            throw TextToolError("Choose a folder such as assets/images.")
        }
    }

    /// A plain file inside the project, reached without a link that leads out of it.
    private func checkFile(_ file: String) throws {
        guard !file.hasPrefix("/"), file.split(separator: "/", omittingEmptySubsequences: false).allSatisfy({ !["", ".", ".."].contains($0) }) else { throw DeletionError.notCovered }
        var info = stat()
        guard lstat(project + "/" + file, &info) == 0 else { throw DeletionError.missing }
        guard info.st_mode & S_IFMT == S_IFREG else { throw DeletionError.symbolicLink }
        try checkPlace(file.deletingLastPathComponent)
    }

    private func checkPlace(_ folder: String) throws {
        guard let root = DeletionGuard.realPath(project), let place = DeletionGuard.realPath(folder.isEmpty ? project : project + "/" + folder), place.isPath(inside: root) else {
            throw DeletionError.symbolicLink
        }
    }
}
