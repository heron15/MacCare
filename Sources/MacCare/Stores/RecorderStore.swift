// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AVFoundation
import AppKit
import MacCareCore
import Observation
import SwiftUI

@MainActor
@Observable
final class RecorderStore {
    enum Phase: Equatable {
        case idle
        case countingDown(Int)
        case recording
        case paused
        case saving
    }

    private static let preference = Preference(key: "recorder.options", defaultValue: RecorderOptions())

    private(set) var phase: Phase = .idle
    /// Recorded time without pauses, updated every second for display.
    private(set) var elapsed: TimeInterval = 0
    var options: RecorderOptions { didSet { if options != oldValue { Self.preference.save(options) } } }

    @ObservationIgnored private var recorder: ScreenRecorder?
    @ObservationIgnored private var camera: CameraBubble?
    @ObservationIgnored private var setupPanel: FloatingPanel?
    @ObservationIgnored private var controlPanel: FloatingPanel?
    @ObservationIgnored private var areaFrame: FloatingPanel?
    @ObservationIgnored private var areaSession: OverlaySession<AreaPickerView>?
    @ObservationIgnored private var preparation: Task<Void, Never>?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var runningSince: Date?
    @ObservationIgnored private var elapsedBeforePause: TimeInterval = 0

    init() {
        options = Self.preference.load()
        if options.displayID == nil { options.displayID = NSScreen.main?.displayID }
    }

    var isActive: Bool { phase != .idle }

    /// What the shortcut does: open the options, or finish a running recording.
    func toggle() {
        switch phase {
        case .idle: if setupPanel == nil { openSetup() } else { closeSetup() }
        case .countingDown: cancelCountdown()
        case .recording, .paused: Task { await stop() }
        case .saving: break
        }
    }

    // MARK: - Setup window

    func openSetup() {
        guard phase == .idle, setupPanel == nil else { return }
        let panel = FloatingPanel(size: CGSize(width: 380, height: 10))
        panel.setContent(RecorderSetupView().environment(self))
        panel.setContentSize(panel.contentView?.fittingSize ?? .zero)
        panel.onEscape = { [weak self] in self?.closeSetup() }
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        setupPanel = panel
    }

    func closeSetup() {
        setupPanel?.close()
        setupPanel = nil
    }

    /// Lets the user draw the area to record on any screen.
    func chooseArea() {
        guard areaSession == nil else { return }
        closeSetup()
        let session = OverlaySession<AreaPickerView>()
        session.open { screen in
            let view = AreaPickerView(size: screen.frame.size)
            if screen.displayID == options.displayID, let area = options.visibleArea {
                view.model = SelectionModel(bounds: view.bounds, rect: area)
            }
            view.onCancel = { [weak self] in self?.finishArea(nil, on: screen) }
            view.onConfirm = { [weak self, weak view] in
                if let rect = view?.model.rect { self?.finishArea(rect, on: screen) }
            }
            view.onRecord = { [weak self, weak view] in
                if let rect = view?.model.rect { self?.finishArea(rect, on: screen, records: true) }
            }
            return (view, nil)
        }
        areaSession = session
    }

    private func finishArea(_ area: CGRect?, on screen: NSScreen, records: Bool = false) {
        areaSession?.close()
        areaSession = nil
        if let area {
            options.displayID = screen.displayID
            // The whole screen is stored as no area, so it still fits after a resolution change.
            options.area = area.size == screen.frame.size ? nil : area
        }
        if records { start() } else { openSetup() }
    }

    // MARK: - Recording

    func start() {
        guard phase == .idle else { return }
        closeSetup()
        phase = .countingDown(options.countdown)
        preparation = Task {
            do {
                try await prepareAndStart()
            } catch is CancellationError {
                reset()
            } catch {
                reset()
                let permission: Permission? = error as? CaptureError == .noPermission ? .screenRecording : nil
                ToolAlert.show("The recording could not start", error.localizedDescription, permission: permission)
            }
        }
    }

    private func prepareAndStart() async throws {
        guard ScreenCapturer.hasPermission else {
            Permission.requestScreenRecording()
            throw CaptureError.noPermission
        }
        if options.microphoneID != nil { try await requireAccess(to: .audio, name: "microphone") }
        if options.cameraID != nil { try await requireAccess(to: .video, name: "camera") }

        let screen = options.screen
        let region = options.visibleArea.map(screen.globalRect) ?? screen.frame
        if options.visibleArea != nil { showAreaFrame(region) }
        if let cameraID = options.cameraID { camera = try CameraBubble(deviceID: cameraID, options: options, region: region) }
        showControls(on: screen)
        for remaining in stride(from: options.countdown, to: 0, by: -1) {
            phase = .countingDown(remaining)
            try await Task.sleep(for: .seconds(1))
        }
        try Task.checkCancellation()

        let url = try CaptureFile.url(prefix: "Recording", fileExtension: "mp4", in: URL(fileURLWithPath: options.folder))
        var request = RecordingRequest(displayID: screen.displayID, outputURL: url)
        request.area = options.visibleArea
        request.maximumHeight = options.resolution.maximumHeight
        request.frameRate = options.frameRate
        request.codec = options.codec
        request.includesSystemAudio = options.recordsSystemAudio
        request.microphoneID = options.microphoneID
        request.reducesNoise = options.reducesNoise
        request.showsCursor = options.showsCursor
        request.ownVisibleWindows = camera.map { [$0.windowID] } ?? []

        let recorder = ScreenRecorder { [weak self] error in
            Task { @MainActor in await self?.stop(because: error) }
        }
        try await recorder.start(request)
        self.recorder = recorder
        elapsed = 0
        elapsedBeforePause = 0
        runningSince = .now
        phase = .recording
        startTicker()
    }

    private func requireAccess(to type: AVMediaType, name: String) async throws {
        guard await AVCaptureDevice.requestAccess(for: type) else {
            throw CaptureError.failed("MacCare may not use the \(name). Allow it under Privacy & Security in System Settings, or turn it off for this recording.")
        }
    }

    func cancelCountdown() { preparation?.cancel() }

    func pauseOrResume() {
        switch phase {
        case .recording:
            recorder?.pause()
            updateElapsed()
            elapsedBeforePause = elapsed
            runningSince = nil
            phase = .paused
        case .paused:
            recorder?.resume()
            runningSince = .now
            phase = .recording
        default: break
        }
    }

    /// Finishes the file. After a failure, whatever was recorded before it is still saved.
    func stop(because failure: Error? = nil) async {
        guard phase == .recording || phase == .paused, let recorder else { return }
        phase = .saving
        do {
            let url = try await recorder.stop()
            reset()
            if let failure {
                ToolAlert.show("The recording ended early", "\(failure.localizedDescription)\nThe part before that was saved as \(url.lastPathComponent).")
            } else {
                Toast.shared.show("Recording saved", file: url)
            }
        } catch {
            reset()
            ToolAlert.show("The recording could not be saved", (failure ?? error).localizedDescription)
        }
    }

    private func reset() {
        ticker?.cancel()
        camera?.close()
        controlPanel?.close()
        areaFrame?.close()
        (camera, controlPanel, areaFrame, recorder, runningSince) = (nil, nil, nil, nil, nil)
        phase = .idle
    }

    // MARK: - Elapsed time

    private func startTicker() {
        ticker = Task {
            while !Task.isCancelled {
                updateElapsed()
                try? await Task.sleep(for: .seconds(0.5))
            }
        }
    }

    private func updateElapsed() {
        if let runningSince { elapsed = elapsedBeforePause + Date.now.timeIntervalSince(runningSince) }
    }

    // MARK: - Windows on screen while recording

    /// MacCare's own windows are left out of the video, except for the camera.
    private func showControls(on screen: NSScreen) {
        let panel = FloatingPanel(size: CGSize(width: 220, height: 44))
        panel.level = .statusBar
        panel.setContent(RecorderControlView().environment(self))
        panel.setFrameOrigin(CGPoint(x: screen.visibleFrame.midX - 110, y: screen.visibleFrame.minY + 24))
        panel.orderFrontRegardless()
        controlPanel = panel
    }

    private func showAreaFrame(_ region: CGRect) {
        let frame = region.insetBy(dx: -3, dy: -3)
        let panel = FloatingPanel(size: frame.size, isMovable: false)
        panel.ignoresMouseEvents = true
        panel.hasShadow = false
        panel.setContent(Rectangle().strokeBorder(.red, lineWidth: 2).frame(width: frame.width, height: frame.height))
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        areaFrame = panel
    }
}
