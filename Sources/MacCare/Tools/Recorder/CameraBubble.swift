// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

@preconcurrency import AVFoundation
import AppKit

/// The camera picture in a round or square window. It is on screen while recording,
/// so the video shows exactly what the user sees, and it can be dragged anywhere.
@MainActor
final class CameraBubble {
    private let session = AVCaptureSession()
    private let panel: FloatingPanel

    /// `region` is the recorded part of the screen in global coordinates.
    init(deviceID: String, options: RecorderOptions, region: CGRect) throws {
        guard let device = AVCaptureDevice(uniqueID: deviceID) else {
            throw NSError(domain: "MacCare", code: 1, userInfo: [NSLocalizedDescriptionKey: "The selected camera is not connected."])
        }
        let input = try AVCaptureDeviceInput(device: device)
        if session.canSetSessionPreset(.high) { session.sessionPreset = .high }
        if session.canAddInput(input) { session.addInput(input) }

        // A small recording area gets a smaller camera, so it never covers most of the video.
        let side = min(options.cameraSize.points, min(region.width, region.height) * 0.45)
        panel = FloatingPanel(size: CGSize(width: side, height: side))
        panel.level = .statusBar

        let view = NSView(frame: CGRect(x: 0, y: 0, width: side, height: side))
        view.wantsLayer = true
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        preview.cornerRadius = options.cameraShape == .circle ? side / 2 : side * 0.1
        preview.masksToBounds = true
        preview.borderColor = .white
        preview.borderWidth = 3
        if let connection = preview.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        view.layer?.addSublayer(preview)
        panel.contentView = view

        let margin = min(24, side * 0.12)
        let isLeft = [.bottomLeft, .topLeft].contains(options.cameraCorner)
        let isBottom = [.bottomLeft, .bottomRight].contains(options.cameraCorner)
        panel.setFrameOrigin(CGPoint(
            x: isLeft ? region.minX + margin : region.maxX - side - margin,
            y: isBottom ? region.minY + margin : region.maxY - side - margin
        ))
        panel.orderFrontRegardless()
        // Starting a camera takes up to a second and would freeze the app on the main thread.
        let session = session
        Task.detached { session.startRunning() }
    }

    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }

    func close() {
        panel.close()
        let session = session
        Task.detached { session.stopRunning() }
    }
}
