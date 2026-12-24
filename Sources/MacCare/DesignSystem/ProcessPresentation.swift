// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

extension ProcessKind {
    var title: String {
        switch self {
        case .app: "Apps"
        case .developer: "Developer"
        case .background: "Background"
        case .system: "macOS"
        }
    }

    var symbol: String {
        switch self {
        case .app: "app"
        case .developer: "hammer"
        case .background: "gearshape.2"
        case .system: "apple.logo"
        }
    }
}

extension ProcessGroup {
    /// Project and port for developer tools, otherwise the number of helper processes.
    var subtitle: String? {
        var parts: [String] = []
        if let projectName { parts.append(projectName) }
        if !ports.isEmpty { parts.append(portText) }
        if parts.isEmpty, members.count > 1 { parts.append("\(members.count) processes") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var portText: String {
        "port " + ports.prefix(3).map(String.init).joined(separator: ", ") + (ports.count > 3 ? "…" : "")
    }
}

struct ProcessIcon: View {
    let group: ProcessGroup
    var size: CGFloat = 20

    var body: some View {
        Group {
            if let path = group.bundlePath {
                Image(nsImage: AppIconCache.shared.icon(for: path)).resizable()
            } else {
                Image(systemName: group.kind.symbol)
                    .font(.system(size: size * 0.65))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

@MainActor
private final class AppIconCache {
    static let shared = AppIconCache()
    private var icons: [String: NSImage] = [:]

    func icon(for path: String) -> NSImage {
        if let icon = icons[path] { return icon }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icons[path] = icon
        return icon
    }
}
