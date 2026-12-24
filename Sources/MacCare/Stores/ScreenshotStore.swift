import AppKit
import MacCareCore
import Observation

struct ScreenshotSettings: Codable, Equatable {
    var folder = URL.picturesDirectory.appending(path: "MacCare").path
    /// Also saves a file when the screenshot is copied.
    var savesOnCopy = false
}

@MainActor
@Observable
final class ScreenshotStore {
    enum Mode { case area, fullScreen }

    private static let preference = Preference(key: "screenshot.settings", defaultValue: ScreenshotSettings())

    var settings: ScreenshotSettings { didSet { Self.preference.save(settings) } }

    @ObservationIgnored private var session: OverlaySession<ScreenshotView>?
    @ObservationIgnored private var isCapturing = false

    init() {
        settings = Self.preference.load()
    }

    /// Freezes all screens and lets the user select, draw, copy and save.
    func capture(_ mode: Mode) async {
        guard session == nil, !isCapturing else { return }
        guard Permission.screenRecording.isGranted else {
            ScreenCapturer.requestPermission()
            ToolAlert.show("MacCare cannot see the screen yet", Permission.screenRecording.explanation, permission: .screenRecording)
            return
        }
        isCapturing = true
        defer { isCapturing = false }
        do {
            let target = NSScreen.underPointer
            let images = try await ScreenCapturer.captureAllDisplays()
            open(images, fullScreen: mode == .fullScreen ? target : nil)
        } catch {
            ToolAlert.show("The screenshot failed", error.localizedDescription)
        }
    }

    private func open(_ images: [CGDirectDisplayID: CGImage], fullScreen: NSScreen?) {
        let session = OverlaySession<ScreenshotView>()
        session.open { screen in
            guard let image = images[screen.displayID] else { return nil }
            let view = ScreenshotView(image: image, size: screen.frame.size)
            view.onCancel = { [weak self] in self?.close() }
            view.onConfirm = { [weak self, weak view] in if let view { self?.finish(.copy, view: view) } }
            view.onCommand = { [weak self, weak view] command in if let view { self?.finish(command, view: view) } }
            return (view, image)
        }
        self.session = session
        if let fullScreen { session.views.first { $0.screen == fullScreen }?.view.model.selectAll() }
    }

    private func finish(_ command: ScreenshotView.Command, view: ScreenshotView) {
        guard command != .cancel else { return close() }
        guard let image = view.export() else { return }
        let scale = CGFloat(view.image.width) / view.bounds.width
        close()
        Task {
            guard let png = await Task.detached(operation: { ImageCoding.png(from: image, scale: scale) }).value else {
                return ToolAlert.show("The screenshot failed", "The picture could not be created.")
            }
            if command == .copy { copy(png) }
            if command == .save || settings.savesOnCopy { save(png) } else { Toast.shared.show("Screenshot copied") }
        }
    }

    private func copy(_ png: Data) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
    }

    private func save(_ png: Data) {
        do {
            let url = try CaptureFile.url(prefix: "Screenshot", fileExtension: "png", in: URL(fileURLWithPath: settings.folder))
            try png.write(to: url, options: .atomic)
            Toast.shared.show("Screenshot saved", file: url)
        } catch {
            ToolAlert.show("The screenshot could not be saved", error.localizedDescription)
        }
    }

    private func close() {
        session?.close()
        session = nil
    }
}
