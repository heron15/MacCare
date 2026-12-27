// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A picture, icon, sound or other file that a Flutter app brings along.
public struct FlutterAsset: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, CaseIterable {
        case image, vector, animation, sound, video, font, other

        init(path: String) {
            switch (path as NSString).pathExtension.lowercased() {
            case "png", "jpg", "jpeg", "webp", "gif", "bmp", "heic", "ico", "avif": self = .image
            case "svg": self = .vector
            // Told apart from other JSON by its folder, because reading every file would take long.
            case "json" where path.localizedCaseInsensitiveContains("anim") || path.localizedCaseInsensitiveContains("lottie"): self = .animation
            case "lottie", "riv": self = .animation
            case "mp3", "wav", "ogg", "m4a", "aac", "flac": self = .sound
            case "mp4", "mov", "webm", "m4v": self = .video
            case "ttf", "otf", "ttc", "woff", "woff2": self = .font
            default: self = .other
            }
        }
    }

    public enum Usage: Sendable, Equatable {
        case used
        /// The code puts the path together while the app runs, so nobody can tell from outside.
        case possible
        case unused
    }

    /// As the code writes it, such as `assets/images/logo.png`.
    public let path: String
    /// The file itself and its larger versions in folders such as `2.0x`. Relative to the project.
    public internal(set) var files: [String]
    public internal(set) var size: Int64
    public internal(set) var date: Date
    /// Constants that hold the path, such as `AssetsPath.logo`.
    public internal(set) var constants: [String] = []
    public internal(set) var usage: Usage = .unused
    /// Files that use it, relative to the project.
    public internal(set) var places: [String] = []
    /// Whether `pubspec.yaml` puts it into the app.
    public internal(set) var isBundled = false

    public var id: String { path }
    public var name: String { path.lastPathComponent }
    public var folder: String { path.deletingLastPathComponent }
    public var kind: Kind { Kind(path: path) }
    /// Nothing uses it, and it still makes the app larger or the code longer. A file that is not part of the app, such as
    /// the license of a font or the input of a tool, does neither.
    public var isUnused: Bool { usage == .unused && (isBundled || !constants.isEmpty) }
}

/// A constant in the code whose file is gone. The app fails when it uses it.
public struct MissingAsset: Sendable, Equatable, Identifiable {
    public let constant: String
    public let path: String
    /// The Dart file, relative to the project.
    public let file: String

    public var id: String { "\(file)#\(constant)" }
}

/// A color in a class of the project, such as `AppColors.primary`.
public struct FlutterColor: Sendable, Equatable, Identifiable {
    public let constant: String
    /// `0xAARRGGBB`. Nil when the code writes it in another way.
    public let value: UInt32?
    public let file: String
    public internal(set) var isUsed: Bool

    public var id: String { "\(file)#\(constant)" }
}

/// Where constants of one kind are kept.
public struct DartHome: Sendable, Equatable {
    public let file: String
    public let className: String
}

/// Everything about one Flutter project that its files tell.
public struct FlutterCode: Sendable, Equatable {
    public internal(set) var assets: [FlutterAsset] = []
    public internal(set) var missing: [MissingAsset] = []
    public internal(set) var colors: [FlutterColor] = []
    /// Packages that a Dart file imports.
    public internal(set) var importedPackages: Set<String> = []
    /// Where new constants go. Nil when the project has no such class yet.
    public internal(set) var assetHome: DartHome?
    public internal(set) var colorHome: DartHome?
    /// Dart files with a constant for one of the assets.
    public internal(set) var constantFiles: Set<String> = []
    /// The project creates its asset names with a tool such as flutter_gen, so they all look used.
    public internal(set) var hasGeneratedNames = false

    public init() {}

    /// Folders that already hold assets.
    public var folders: [String] { Set(assets.map(\.folder)).sorted() }

    /// Where the project keeps files like this one. A usual name when it has none yet.
    public func usualFolder(for kind: FlutterAsset.Kind) -> String {
        let counts = Dictionary(assets.lazy.filter { $0.kind == kind }.map { ($0.folder, 1) }, uniquingKeysWith: +)
        if let most = counts.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }) { return most.key }
        return switch kind {
        case .image: "assets/images"
        case .vector: "assets/icons"
        case .animation: "assets/animations"
        case .sound: "assets/audios"
        case .video: "assets/videos"
        case .font: "assets/fonts"
        case .other: "assets/data"
        }
    }
}

// MARK: - Finding out what is used

/// Connects the files of a project with the code. Works on what was read before and opens no files.
struct FlutterCodeAnalyzer {
    struct AssetFile {
        /// Relative to the project.
        let path: String
        let size: Int64
        let date: Date
    }

    let files: [AssetFile]
    let bundle: PubspecAssets
    /// By path relative to the project.
    let dart: [String: DartFacts]
    /// Values in settings and data files that could name an asset, by file.
    let mentions: [String: Set<String>]

    private struct Constant {
        let file: String
        let source: DartConstant
        let value: String
    }

    func analyze() -> FlutterCode {
        var result = FlutterCode()
        result.assets = groupedAssets()
        result.hasGeneratedNames = dart.keys.contains { $0.hasSuffix(".gen.dart") }
        result.importedPackages = dart.values.reduce(into: []) { $0.formUnion($1.packages) }

        let values = resolvedConstants()
        let constants = dart.sorted { $0.key < $1.key }.flatMap { file, facts in
            facts.constants.compactMap { constant in
                values[Self.key(file, constant.fullName)].map { Constant(file: file, source: constant, value: $0) }
            }
        }
        connect(constants, values: values, to: &result)
        result.assetHome = Self.home(constants.filter { $0.value.contains("/") && $0.value.contains(".") && isAssetPath($0.value) }.map { ($0.file, $0.source.className) }, words: ["asset", "image", "icon"])
        addColors(to: &result)
        return result
    }

    // MARK: Files

    /// `assets/images/2.0x/logo.png` belongs to `assets/images/logo.png`.
    static func mainPath(of path: String) -> String {
        let folder = path.deletingLastPathComponent
        guard folder.lastPathComponent.wholeMatch(of: /\d+(\.\d+)?x/) != nil else { return path }
        return folder.deletingLastPathComponent + "/" + path.lastPathComponent
    }

    private func groupedAssets() -> [FlutterAsset] {
        var assets: [String: FlutterAsset] = [:]
        for file in files.sorted(by: { $0.path.count < $1.path.count }) {
            let path = Self.mainPath(of: file.path)
            if var asset = assets[path] {
                asset.files.append(file.path)
                asset.size += file.size
                asset.date = max(asset.date, file.date)
                assets[path] = asset
            } else {
                var asset = FlutterAsset(path: path, files: [file.path], size: file.size, date: file.date)
                asset.isBundled = bundle.contains(path)
                assets[path] = asset
            }
        }
        return assets.values.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    private func isAssetPath(_ text: String) -> Bool {
        let first = text.prefix { $0 != "/" }
        return text.hasPrefix("assets/") || files.contains { $0.path.hasPrefix(first + "/") }
    }

    // MARK: Constants

    private static func key(_ file: String, _ name: String) -> String { "\(file)#\(name)" }

    /// Puts together values such as `"$_basePath/images"`. Constants with a part that is not known are left out.
    private func resolvedConstants() -> [String: String] {
        var values: [String: String] = [:]
        var isChanged = true
        // Each round can use the values of the last one. Real code needs two or three.
        while isChanged {
            isChanged = false
            for (file, facts) in dart {
                for constant in facts.constants where values[Self.key(file, constant.fullName)] == nil {
                    guard case let .string(parts) = constant.value,
                          let value = Self.text(parts, value: { lookUp($0, className: constant.className, file: file, in: values) }) else { continue }
                    values[Self.key(file, constant.fullName)] = value
                    // For other files, which only know the name of the class.
                    if values[constant.fullName] == nil { values[constant.fullName] = value }
                    isChanged = true
                }
            }
        }
        return values
    }

    private func lookUp(_ name: String, className: String?, file: String, in values: [String: String]) -> String? {
        if name.contains(".") { return values[Self.key(file, name)] ?? values[name] }
        if let className { return values[Self.key(file, "\(className).\(name)")] }
        return dart[file]?.constants.first { $0.name == name }.flatMap { values[Self.key(file, $0.fullName)] }
    }

    /// Nil when a part is unknown.
    private static func text(_ parts: [DartLexer.Part], value: (String) -> String?) -> String? {
        var result = ""
        for part in parts {
            switch part {
            case let .text(text): result += text
            case let .name(name):
                guard let text = value(name) else { return nil }
                result += text
            case .unknown: return nil
            }
        }
        return result
    }

    // MARK: Usage

    private func connect(_ constants: [Constant], values: [String: String], to result: inout FlutterCode) {
        let index = AssetIndex(result.assets.map(\.path))
        var used: [Set<String>] = Array(repeating: [], count: result.assets.count)
        var possible = used

        for constant in constants {
            // A constant without a class name in front can only be used in its own file.
            let key = DartFacts.key(constant.source.fullName)
            var places = dart.filter { $0.value.members.contains(key) }.map(\.key)
            if dart[constant.file]?.ownUses.contains(constant.source.name) == true { places.append(constant.file) }
            if let asset = index.exact(constant.value) {
                result.assets[asset].constants.append(constant.source.fullName)
                result.constantFiles.insert(constant.file)
                used[asset].formUnion(places)
            } else if constant.value.contains("/"), !places.isEmpty, index.isFolder(constant.value) {
                for asset in index.starting(with: constant.value) { possible[asset].formUnion(places) }
            } else if (constant.value.lastPathComponent as NSString).pathExtension.count > 1, constant.value.contains("/"),
                      !constant.value.contains(":"), isAssetPath(constant.value) {
                result.missing.append(MissingAsset(constant: constant.source.fullName, path: constant.value, file: constant.file))
            }
        }
        for (file, facts) in dart {
            for parts in facts.strings {
                connect(parts, in: file, values: values, index: index, used: &used, possible: &possible)
            }
        }
        for (file, texts) in mentions {
            for text in texts { for asset in index.named(text) { used[asset].insert(file) } }
        }
        for asset in result.assets.indices {
            result.assets[asset].usage = used[asset].isEmpty ? (possible[asset].isEmpty ? .unused : .possible) : .used
            result.assets[asset].places = (used[asset].isEmpty ? possible[asset] : used[asset]).sorted()
        }
    }

    private func connect(_ parts: [DartLexer.Part], in file: String, values: [String: String], index: AssetIndex, used: inout [Set<String>], possible: inout [Set<String>]) {
        var start = ""
        var end = ""
        var isComplete = true
        for part in parts {
            var known: String?
            switch part {
            case let .text(text): known = text
            case let .name(name):
                known = lookUp(name, className: nil, file: file, in: values)
                // The path can also be a part of a longer text.
                if let known, let asset = index.exact(known) { used[asset].insert(file) }
            case .unknown: break
            }
            if let known { if isComplete { start += known } else { end += known } } else { (isComplete, end) = (false, "") }
        }
        if isComplete {
            for asset in index.named(start) { used[asset].insert(file) }
            // `assets/` alone is mostly taken off or put in front of something.
            if start.hasSuffix("/"), start.dropLast().contains("/") { for asset in index.starting(with: start) { possible[asset].insert(file) } }
        } else if start.contains("/") || (start.count > 2 && (end as NSString).pathExtension.count > 1) {
            for asset in index.starting(with: start, ending: end) { possible[asset].insert(file) }
        } else if start.isEmpty, end.hasPrefix("/"), end.contains(".") {
            for asset in index.named(String(end.dropFirst())) { used[asset].insert(file) }
        }
    }

    // MARK: Colors

    private func addColors(to result: inout FlutterCode) {
        var homes: [(String, String)] = []
        for (file, facts) in dart.sorted(by: { $0.key < $1.key }) {
            for constant in facts.constants {
                // A private color belongs to one widget and is not part of the palette.
                guard case let .color(value) = constant.value, !constant.name.hasPrefix("_"), !constant.className.hasPrefix("_") else { continue }
                homes.append((file, constant.className))
                let key = DartFacts.key(constant.fullName)
                let isUsed = facts.ownUses.contains(constant.name) || dart.contains { $0.value.members.contains(key) }
                result.colors.append(FlutterColor(constant: constant.fullName, value: value, file: file, isUsed: isUsed))
            }
        }
        result.colorHome = Self.home(homes, words: ["color", "colour", "palette"])
    }

    /// The class with a fitting name and the most constants.
    private static func home(_ places: [(file: String, className: String)], words: [String]) -> DartHome? {
        let fitting = places.filter { place in !place.className.hasPrefix("_") && words.contains { place.className.lowercased().contains($0) } }
        let counts = Dictionary(grouping: fitting) { "\($0.file)#\($0.className)" }
        return counts.max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }.map { DartHome(file: $0.value[0].file, className: $0.value[0].className) }
    }
}

/// Finds assets by the different ways code names them.
private struct AssetIndex {
    let paths: [String]
    private var byPath: [String: Int] = [:]
    /// By every ending of the path. `AssetSource('audios/tap.mp3')` leaves the first folder out, for example.
    private var byEnding: [String: [Int]] = [:]

    init(_ paths: [String]) {
        self.paths = paths
        for (index, path) in paths.enumerated() {
            byPath[path] = index
            var ending = Substring(path)
            while true {
                byEnding[String(ending), default: []].append(index)
                guard let slash = ending.firstIndex(of: "/") else { break }
                ending = ending[ending.index(after: slash)...]
            }
        }
    }

    func exact(_ path: String) -> Int? { byPath[path] }
    func named(_ text: String) -> [Int] { byEnding[text.hasPrefix("/") ? String(text.dropFirst()) : text] ?? [] }
    func isFolder(_ path: String) -> Bool { !starting(with: path.hasSuffix("/") ? path : path + "/").isEmpty }

    func starting(with start: String, ending end: String = "") -> [Int] {
        paths.indices.filter { index in
            let path = paths[index]
            guard path.hasSuffix(end) else { return false }
            if path.hasPrefix(start) { return true }
            // Without the first folder, or only the start of the file name.
            if start.contains("/") { return path.drop { $0 != "/" }.dropFirst().hasPrefix(start) }
            return path.lastPathComponent.hasPrefix(start)
        }
    }
}
