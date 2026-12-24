// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import ScreenCaptureKit

public enum CaptureError: LocalizedError, Equatable {
    case noPermission
    case displayNotFound
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .noPermission: "Allow MacCare under Screen & System Audio Recording in System Settings, then reopen MacCare."
        case .displayNotFound: "The selected screen is no longer connected."
        case let .failed(message): message
        }
    }
}

public enum ScreenCapturer {
    public static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    /// Shows the system prompt the first time. Later calls do nothing.
    public static func requestPermission() { CGRequestScreenCaptureAccess() }

    /// A full-resolution picture of every display, taken together.
    public static func captureAllDisplays() async throws -> [CGDirectDisplayID: CGImage] {
        guard hasPermission else { throw CaptureError.noPermission }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        return try await withThrowingTaskGroup(of: (CGDirectDisplayID, CGImage).self) { group in
            for display in content.displays {
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let configuration = SCStreamConfiguration()
                let scale = CGFloat(filter.pointPixelScale)
                configuration.width = Int((filter.contentRect.width * scale).rounded())
                configuration.height = Int((filter.contentRect.height * scale).rounded())
                configuration.showsCursor = false
                configuration.captureResolution = .best
                let id = display.displayID
                // Not changed after this point, so handing them to the child task is safe.
                nonisolated(unsafe) let request = (filter: filter, configuration: configuration)
                group.addTask {
                    (id, try await SCScreenshotManager.captureImage(contentFilter: request.filter, configuration: request.configuration))
                }
            }
            return try await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
    }
}
