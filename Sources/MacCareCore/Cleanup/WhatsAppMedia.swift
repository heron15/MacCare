// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import Foundation

public enum WhatsAppMediaKind: String, Sendable, CaseIterable, Identifiable {
    case photos, videos, voice, documents

    public var id: Self { self }
}

/// One file received or sent in WhatsApp.
public struct WhatsAppFile: Sendable, Equatable {
    public let path: String
    public let kind: WhatsAppMediaKind
    public let size: Int64
    /// When it arrived on this Mac.
    public let date: Date
}

public enum WhatsAppScan: Sendable, Equatable {
    case files([WhatsAppFile])
    case notInstalled
    /// macOS does not let the app read the folder.
    case accessDenied
    /// WhatsApp is there, but stores its files in a way this version does not know.
    case unknownLayout
}

/// Finds and removes media that WhatsApp downloaded. Chats, contacts and the login are in other files, which are never touched.
public struct WhatsAppCleaner: Sendable {
    static let containers = ["group.net.whatsapp.WhatsApp.shared", "group.net.whatsapp.WhatsAppSMB.shared"].map { "Library/Group Containers/" + $0 }
    static let mediaFolder = "Message/Media"

    let homeDirectory: String
    let service: CleanupService

    public init() {
        self.init(homeDirectory: NSHomeDirectory())
    }

    init(homeDirectory: String, configure: (inout CleanupService) -> Void = { _ in }) {
        self.homeDirectory = homeDirectory
        var service = CleanupService(homeDirectory: homeDirectory, rules: Self.rules)
        // Checked for every file, so it only looks at open apps.
        service.activity = { .apps() }
        configure(&service)
        self.service = service
    }

    // MARK: - Finding

    public func scan() async throws -> WhatsAppScan { try await inBackground { try find() } }

    private func find() throws -> WhatsAppScan {
        let manager = FileManager.default
        let containers = Self.containers.map { homeDirectory + "/" + $0 }.filter(manager.fileExists)
        guard !containers.isEmpty else { return .notInstalled }

        var files: [WhatsAppFile] = []
        var hasMediaFolder = false
        var hasChats = false
        for container in containers {
            let names: [String]
            do { names = try manager.contentsOfDirectory(atPath: container) } catch { return .accessDenied }
            let media = container + "/" + Self.mediaFolder
            var isFolder: ObjCBool = false
            if manager.fileExists(atPath: media, isDirectory: &isFolder), isFolder.boolValue {
                hasMediaFolder = true
                files += try Self.files(in: media)
            }
            hasChats = hasChats || names.contains { $0.hasSuffix(".sqlite") }
        }
        if hasMediaFolder { return .files(files) }
        // Without chats, the app is only there but was never used.
        return hasChats ? .unknownLayout : .files([])
    }

    private static func files(in folder: String) throws -> [WhatsAppFile] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey, .creationDateKey, .contentModificationDateKey]
        // Does not follow links.
        guard let enumerator = FileManager.default.enumerator(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]) else { return [] }
        var files: [WhatsAppFile] = []
        while let url = enumerator.nextObject() as? URL {
            if files.count.isMultiple(of: 256) { try Task.checkCancellation() }
            guard let kind = kind(ofExtension: url.pathExtension), let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            let date = max(values.creationDate ?? .distantPast, values.contentModificationDate ?? .distantPast)
            files.append(WhatsAppFile(path: url.path, kind: kind, size: Int64(values.totalFileAllocatedSize ?? 0), date: date))
        }
        return files
    }

    static func kind(ofExtension fileExtension: String) -> WhatsAppMediaKind? {
        let fileExtension = fileExtension.lowercased()
        return WhatsAppMediaKind.allCases.first { extensions[$0]!.contains(fileExtension) }
    }

    /// Anything else stays, such as databases and the small previews (`.thumb`) that keep the chat readable.
    private static let extensions: [WhatsAppMediaKind: Set<String>] = [
        .photos: ["jpg", "jpeg", "png", "heic", "gif", "webp", "tif", "tiff", "bmp"],
        .videos: ["mp4", "mov", "m4v", "3gp", "mkv", "avi", "webm"],
        .voice: ["opus", "ogg", "m4a", "aac", "mp3", "amr", "wav", "caf"],
        .documents: ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "txt", "rtf", "csv", "zip", "rar", "7z", "apk", "epub", "psd", "ai", "svg"],
    ]

    // MARK: - Removing

    /// Moves the files to the Trash. Every file is checked again just before.
    public func remove(_ files: [WhatsAppFile], progress: @escaping @Sendable (_ completed: Int) -> Void = { _ in }) async -> CleanupReport {
        let items = files.map { file in
            CleanupItem(ruleID: Self.ruleID(file.kind), path: file.path, title: file.path.lastPathComponent, size: file.size, lastModified: file.date, blockedReason: nil)
        }
        return await service.remove(items, projectRoots: [], progress: progress)
    }

    public static var isRunning: Bool { ActivitySnapshot.apps().isRunning(anyOf: apps) }

    /// Asks WhatsApp to close, as its Quit menu does.
    @MainActor
    public static func quitWhatsApp() {
        for app in NSWorkspace.shared.runningApplications where apps.contains(app.bundleIdentifier ?? "") { app.terminate() }
    }

    private static let apps = ["net.whatsapp.WhatsApp", "net.whatsapp.WhatsAppSMB"]
    private static func ruleID(_ kind: WhatsAppMediaKind) -> String { "whatsapp-" + kind.rawValue }

    public static func rule(_ kind: WhatsAppMediaKind) -> CleanupRule { rules.first { $0.id == ruleID(kind) }! }

    static let rules: [CleanupRule] = WhatsAppMediaKind.allCases.map { kind in
        let (name, detail) = switch kind {
        case .photos: ("Photos", "Pictures, stickers and GIFs from your chats.")
        case .videos: ("Videos", "Videos from your chats, usually the largest files.")
        case .voice: ("Voice and audio", "Voice messages and audio files.")
        case .documents: ("Documents", "PDF, Office and other files people sent you.")
        }
        return CleanupRule(
            id: ruleID(kind), name: name, detail: detail,
            guide: CleanupGuide(
                effect: "Your messages stay. The removed files no longer open in WhatsApp on this Mac.",
                restore: "Not always. WhatsApp may offer to download a file again, but only if it is still available on its server or on your phone.",
                risk: .medium, riskNote: "Save what you want to keep first. Files on your phone are not touched."
            ),
            category: .applications, safety: .review, removal: .trash,
            source: .files(in: containers.map { $0 + "/" + mediaFolder }, extensions: extensions[kind]!),
            blockingApps: apps
        )
    }
}
