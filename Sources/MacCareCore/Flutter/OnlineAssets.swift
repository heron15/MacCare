// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// An icon, picture or animation that can be downloaded into a project.
public struct OnlineAsset: Sendable, Equatable, Identifiable {
    public enum Content: Sendable, Equatable {
        /// The finished SVG, with `currentColor` where the color goes.
        case icon(svg: String)
        case download(URL, fileExtension: String?)
    }

    public let id: String
    public let name: String
    public let content: Content
    /// A small picture of it. Icons need none.
    public var preview: URL?
    /// Who made it and what the license asks for. Shown before it is added.
    public var credit: String?
    /// Page with the license.
    public var page: URL?
}

/// A family of icons that go well together.
public enum IconFamily: String, Sendable, CaseIterable, Identifiable {
    case all = "All", material = "Material", fontAwesome = "Font Awesome", feather = "Feather", phosphor = "Phosphor", heroicons = "Heroicons"

    public var id: Self { self }

    /// Names of its collections on Iconify.
    var collections: [String] {
        switch self {
        case .all: []
        case .material: ["material-symbols", "material-symbols-light", "ic", "mdi"]
        case .fontAwesome: ["fa6-solid", "fa6-regular", "fa6-brands", "fa-solid", "fa-regular", "fa-brands", "fa"]
        case .feather: ["feather", "fe"]
        case .phosphor: ["ph"]
        case .heroicons: ["heroicons", "heroicons-outline", "heroicons-solid"]
        }
    }
}

public enum OnlineAssetSource: String, Sendable, CaseIterable, Identifiable {
    case icons, pictures, animations

    public var id: Self { self }
}

/// Searches free collections: Iconify for icons, Openverse for pictures and LottieFiles for animations.
/// Contacts them only when asked, sends only the search words, and keeps nothing.
public struct OnlineAssetClient: Sendable {
    private static let agent = "MacCare (macOS app)"
    /// Enough for a photo or a long animation, and far from filling the memory.
    static let largestDownload = 30_000_000

    public init() {}

    /// `needsNoCredit` leaves out pictures whose maker wants to be named.
    public func search(_ words: String, in source: OnlineAssetSource, family: IconFamily = .all, needsNoCredit: Bool = true) async throws -> [OnlineAsset] {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return [] }
        switch source {
        case .icons: return try await icons(words, family: family)
        case .pictures: return try Self.pictures(in: await data(address("https://api.openverse.org/v1/images/", ["q": words, "page_size": "20", "license": needsNoCredit ? "cc0,pdm" : nil])))
        case .animations: return try await animations(words)
        }
    }

    /// The file for a project. `color` such as `#1447E6` paints an icon that has one color.
    public func content(of asset: OnlineAsset, color: String?) async throws -> NewAsset {
        switch asset.content {
        case let .icon(svg):
            return NewAsset(content: .data(Data(Self.painted(svg, color: color).utf8)), name: asset.name, fileExtension: "svg")
        case let .download(url, fileExtension):
            return try await download(url, name: asset.name, fileExtension: fileExtension)
        }
    }

    /// Downloads a file from an address the user entered.
    public func download(from address: String) async throws -> NewAsset {
        guard let url = URL(string: address) else { throw TextToolError("This is not a web address.") }
        return try await download(url)
    }

    func download(_ url: URL, name: String? = nil, fileExtension: String? = nil) async throws -> NewAsset {
        guard ["https", "http"].contains(url.scheme?.lowercased()) else { throw TextToolError("The address must start with https://.") }
        let (data, response) = try await load(URLRequest(url: url))
        let type = response.mimeType?.lowercased()
        guard let found = Self.fileExtension(of: data, type: type) ?? fileExtension ?? (type == "text/html" ? nil : Self.usable(url.pathExtension)) else {
            throw TextToolError("This address does not lead to a picture, animation, sound or font.")
        }
        return NewAsset(content: .data(data), name: name ?? url.deletingPathExtension().lastPathComponent, fileExtension: found)
    }

    // MARK: - Icons

    private struct IconSearch: Decodable { let icons: [String] }

    struct IconSet: Decodable {
        struct Icon: Decodable {
            let body: String
            var width: Double?, height: Double?, left: Double?, top: Double?
        }

        struct Alias: Decodable { let parent: String }

        let prefix: String
        let icons: [String: Icon]
        var aliases: [String: Alias]?
        var width: Double?, height: Double?
    }

    private func icons(_ words: String, family: IconFamily) async throws -> [OnlineAsset] {
        let found = try JSONDecoder().decode(IconSearch.self, from: await data(address("https://api.iconify.design/search", ["query": words, "limit": "96", "prefixes": family == .all ? nil : family.collections.joined(separator: ",")]))).icons
        // One question for each collection instead of one for each icon.
        var names: [String: [String]] = [:]
        for icon in found {
            let parts = icon.split(separator: ":", maxSplits: 1).map(String.init)
            if parts.count == 2, parts.joined().wholeMatch(of: /[a-z0-9-]+/) != nil { names[parts[0], default: []].append(parts[1]) }
        }
        let addresses = try names.sorted { $0.key < $1.key }.map { try address("https://api.iconify.design/\($0.key).json", ["icons": $0.value.joined(separator: ",")]) }
        let pictures = try await withThrowingTaskGroup(of: [String: String].self) { group in
            var result: [String: String] = [:]
            for (index, address) in addresses.enumerated() {
                if index >= 6, let part = try await group.next() { result.merge(part) { $1 } }
                group.addTask {
                    // A collection that does not answer must not hide the others.
                    guard let set = try? JSONDecoder().decode(IconSet.self, from: await data(address)) else { return [:] }
                    return Self.pictures(of: set)
                }
            }
            for try await part in group { result.merge(part) { $1 } }
            return result
        }
        return found.compactMap { id in
            pictures[id].map { svg in
                let parts = id.split(separator: ":")
                return OnlineAsset(id: id, name: String(parts[1]), content: .icon(svg: svg), credit: String(parts[0]), page: URL(string: "https://icon-sets.iconify.design/\(parts[0])/\(parts[1])/"))
            }
        }
    }

    /// Finished SVG files by full name.
    static func pictures(of set: IconSet) -> [String: String] {
        var result: [String: String] = [:]
        for name in Array(set.icons.keys) + Array((set.aliases ?? [:]).keys) {
            guard let icon = set.icons[name] ?? set.aliases?[name].flatMap({ set.icons[$0.parent] }) else { continue }
            // `flutter_svg` cannot move anything and leaves such icons empty.
            guard !icon.body.contains("<animate"), !icon.body.contains("<set "), !icon.body.contains("<style") else { continue }
            let (width, height) = (icon.width ?? set.width ?? 16, icon.height ?? set.height ?? 16)
            let box = [icon.left ?? 0, icon.top ?? 0, width, height].map { $0.formatted(.number.grouping(.never).locale(Locale(identifier: "en_US_POSIX"))) }
            result["\(set.prefix):\(name)"] = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(box[2])\" height=\"\(box[3])\" viewBox=\"\(box.joined(separator: " "))\">\(icon.body)</svg>\n"
        }
        return result
    }

    /// Flutter does not know `currentColor`, so it always becomes a real one.
    public static func painted(_ svg: String, color: String?) -> String {
        let color = color.flatMap { $0.wholeMatch(of: /#[0-9A-Fa-f]{6}/) != nil ? $0 : nil } ?? "#000000"
        return svg.replacingOccurrences(of: "currentColor", with: color)
    }

    // MARK: - Pictures

    static func pictures(in data: Data) throws -> [OnlineAsset] {
        struct Answer: Decodable {
            struct Picture: Decodable {
                let id: String
                var title: String?, url: URL, thumbnail: URL?, creator: String?, license: String, license_version: String?, filetype: String?
                var foreign_landing_url: URL?
            }

            let results: [Picture]
        }
        return try JSONDecoder().decode(Answer.self, from: data).results.map { picture in
            let license = switch picture.license {
            case "cc0": "CC0, no credit needed"
            case "pdm": "Public domain, no credit needed"
            default: "CC \(picture.license.uppercased()) \(picture.license_version ?? ""), name the maker"
            }
            let title = (picture.title ?? "").isEmpty ? "picture" : picture.title!
            return OnlineAsset(
                id: picture.id, name: String((title as NSString).deletingPathExtension.prefix(40)), content: .download(picture.url, fileExtension: usable(picture.filetype ?? "")),
                preview: picture.thumbnail, credit: [picture.creator, license].compactMap(\.self).joined(separator: " · "), page: picture.foreign_landing_url
            )
        }
    }

    // MARK: - Animations

    private func animations(_ words: String) async throws -> [OnlineAsset] {
        var request = URLRequest(url: URL(string: "https://graphql.lottiefiles.com/2022-08")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "query": "query($words: String!) { searchPublicAnimations(query: $words, first: 30) { edges { node { id name jsonUrl gifUrl imageUrl url createdBy { username } } } } }",
            "variables": ["words": words],
        ])
        return try Self.animations(in: await load(request).0)
    }

    static func animations(in data: Data) throws -> [OnlineAsset] {
        struct Answer: Decodable {
            struct Content: Decodable { let searchPublicAnimations: List }
            struct List: Decodable { let edges: [Edge] }
            struct Edge: Decodable { let node: Node }
            struct Node: Decodable {
                struct Maker: Decodable { let username: String? }
                let id: Int
                var name: String?, jsonUrl: URL?, gifUrl: URL?, imageUrl: URL?, url: URL?, createdBy: Maker?
            }

            let data: Content
        }
        return try JSONDecoder().decode(Answer.self, from: data).data.searchPublicAnimations.edges.compactMap { edge in
            let node = edge.node
            guard let file = node.jsonUrl else { return nil }
            let picture = node.imageUrl.flatMap { $0.lastPathComponent.hasPrefix("default_") ? nil : $0 } ?? node.gifUrl
            return OnlineAsset(
                id: String(node.id), name: (node.name ?? "").isEmpty ? "animation" : String(node.name!.prefix(40)), content: .download(file, fileExtension: "json"),
                preview: picture, credit: [node.createdBy?.username.flatMap { $0.hasPrefix("/") ? nil : $0 }, "Lottie Simple License, free to use"].compactMap(\.self).joined(separator: " · "), page: node.url
            )
        }
    }

    // MARK: - Network

    private func address(_ base: String, _ items: [String: String?]) throws -> URL {
        var parts = URLComponents(string: base)
        parts?.queryItems = items.sorted { $0.key < $1.key }.compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
        guard let url = parts?.url else { throw TextToolError("These words cannot be searched for.") }
        return url
    }

    private func data(_ url: URL) async throws -> Data { try await load(URLRequest(url: url)).0 }

    /// A small picture for the list.
    public func preview(_ url: URL) async throws -> Data { try await data(url) }

    private func load(_ request: URLRequest) async throws -> (Data, URLResponse) {
        var request = request
        request.setValue(Self.agent, forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await Self.session.bytes(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            bytes.task.cancel()
            throw TextToolError(status == 429 ? "Too many searches in a short time. Try again in a minute." : "The server answered with error \(status).")
        }
        guard response.expectedContentLength <= Int64(Self.largestDownload) else {
            bytes.task.cancel()
            throw TextToolError("The file is larger than 30 MB.")
        }
        var data = Data()
        if response.expectedContentLength > 0 { data.reserveCapacity(Int(response.expectedContentLength)) }
        for try await byte in bytes {
            data.append(byte)
            if data.count > Self.largestDownload {
                bytes.task.cancel()
                throw TextToolError("The file is larger than 30 MB.")
            }
        }
        return (data, response)
    }

    /// Writes nothing to the disk and keeps no cookies.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    // MARK: - File types

    private static func usable(_ fileExtension: String) -> String? {
        let fileExtension = fileExtension.lowercased()
        return ["png", "jpg", "jpeg", "webp", "gif", "svg", "json", "lottie", "mp3", "wav", "m4a", "ogg", "ttf", "otf", "mp4"].contains(fileExtension) ? fileExtension : nil
    }

    /// Looks at the content first, because servers often name a wrong type.
    static func fileExtension(of data: Data, type: String?) -> String? {
        let start = [UInt8](data.prefix(12))
        if start.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if start.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        if start.starts(with: Array("GIF8".utf8)) { return "gif" }
        if start.starts(with: Array("RIFF".utf8)), start.dropFirst(8).elementsEqual(Array("WEBP".utf8)) { return "webp" }
        switch type {
        case "image/svg+xml": return "svg"
        case "application/json": return "json"
        case "audio/mpeg": return "mp3"
        case "audio/wav", "audio/x-wav": return "wav"
        case "font/ttf": return "ttf"
        case "font/otf": return "otf"
        default: return nil
        }
    }
}
