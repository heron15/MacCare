// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AVFoundation
import AppKit
import MacCareCore

struct RecorderOptions: Codable, Equatable {
    enum Resolution: String, Codable, CaseIterable, Identifiable {
        case original, p2160, p1440, p1080, p720

        var id: Self { self }

        var title: String {
            switch self {
            case .original: "Original"
            case .p2160: "4K (2160p)"
            case .p1440: "1440p"
            case .p1080: "1080p"
            case .p720: "720p"
            }
        }

        var maximumHeight: Int? {
            switch self {
            case .original: nil
            case .p2160: 2160
            case .p1440: 1440
            case .p1080: 1080
            case .p720: 720
            }
        }
    }

    enum CameraShape: String, Codable, CaseIterable, Identifiable {
        case circle, square
        var id: Self { self }
        var title: String { self == .circle ? "Circle" : "Square" }
    }

    enum CameraSize: String, Codable, CaseIterable, Identifiable {
        case small, medium, large
        var id: Self { self }
        var title: String { rawValue.capitalized }
        var points: CGFloat {
            switch self {
            case .small: 140
            case .medium: 200
            case .large: 280
            }
        }
    }

    enum Corner: String, Codable, CaseIterable, Identifiable {
        case bottomRight, bottomLeft, topRight, topLeft
        var id: Self { self }

        var title: String {
            switch self {
            case .bottomRight: "Bottom right"
            case .bottomLeft: "Bottom left"
            case .topRight: "Top right"
            case .topLeft: "Top left"
            }
        }
    }

    var displayID: UInt32?
    /// Points from the top left of the display. Nil records the whole display.
    var area: CGRect?
    var microphoneID: String?
    var reducesNoise = true
    var recordsSystemAudio = true
    var cameraID: String?
    var cameraShape = CameraShape.circle
    var cameraSize = CameraSize.medium
    var cameraCorner = Corner.bottomRight
    var resolution = Resolution.p1080
    var frameRate = 30
    var codec = VideoCodec.h264
    var showsCursor = true
    var countdown = 3
    var folder = URL.moviesDirectory.appending(path: "MacCare").path

    /// The chosen screen, or the main one if it is no longer connected.
    @MainActor
    var screen: NSScreen { NSScreen.screens.first { $0.displayID == displayID } ?? NSScreen.main ?? NSScreen.screens[0] }

    /// The chosen area, limited to the current size of the screen.
    @MainActor
    var visibleArea: CGRect? {
        guard let area, screen.displayID == displayID else { return nil }
        let clipped = area.intersection(CGRect(origin: .zero, size: screen.frame.size))
        return clipped.width >= 16 && clipped.height >= 16 ? clipped : nil
    }
}

enum CaptureDevices {
    static var microphones: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
    }

    static var cameras: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video, position: .unspecified
        ).devices
    }
}
