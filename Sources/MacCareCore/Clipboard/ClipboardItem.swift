// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum ClipboardContent: Sendable, Equatable {
    case text(String)
    case image(png: Data)
    case files([String])
}

public enum ClipboardKind: Int64, Sendable {
    case text = 0, image = 1, files = 2
}

/// A history entry without its full content, so long lists stay light.
public struct ClipboardItem: Sendable, Equatable, Identifiable {
    public let id: Int64
    public let kind: ClipboardKind
    public let preview: String
    public let size: Int64
    public let date: Date
    public let sourceBundleID: String?
    public let isPinned: Bool
    public let thumbnail: Data?
}
