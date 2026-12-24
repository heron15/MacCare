// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

struct TextCaptureSettings: Codable, Equatable {
    var keepsLineBreaks = true
}

/// Copies the text in a part of the screen.
@MainActor
@Observable
final class TextCaptureStore {
    private static let preference = Preference(key: "text.settings", defaultValue: TextCaptureSettings())
    private static let preparedPreference = Preference(key: "text.preparedFor", defaultValue: "")

    var settings: TextCaptureSettings { didSet { Self.preference.save(settings) } }

    @ObservationIgnored private let recognizer: TextRecognizer
    @ObservationIgnored private var session: OverlaySession<TextAreaView>?
    @ObservationIgnored private var panel: FloatingPanel?
    @ObservationIgnored private var isCapturing = false
    @ObservationIgnored private var isPrepared = false
    @ObservationIgnored private var reading: Task<Void, Never>?

    init(recognizer: TextRecognizer = TextRecognizer(bangla: .bundled)) {
        self.recognizer = recognizer
        settings = Self.preference.load()
    }

    var readsBangla: Bool { recognizer.readsBangla }

    /// macOS builds its text models once for every version of an app, which takes up to a minute.
    /// Doing it in the background after an update means the user never waits for it.
    func prepareAfterUpdate() {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleVersion"] ?? "") on \(ProcessInfo.processInfo.operatingSystemVersionString)"
        guard !isPrepared, Self.preparedPreference.load() != version else { return }
        isPrepared = true
        Task(priority: .utility) {
            await recognizer.prepare()
            Self.preparedPreference.save(version)
        }
    }

    /// Freezes all screens and lets the user select the text.
    func capture() async {
        guard session == nil, !isCapturing, ToolAlert.canSeeScreen() else { return }
        isCapturing = true
        defer { isCapturing = false }
        prepare()
        do {
            open(try await ScreenCapturer.captureAllDisplays())
        } catch {
            ToolAlert.show("The text could not be copied", error.localizedDescription)
        }
    }

    /// Closes everything and forgets the text.
    func stop() {
        closeSession()
        closePanel()
        guard let reading else { return }
        reading.cancel()
        self.reading = nil
        Toast.shared.hide()
    }

    /// Loads the models while the user selects.
    private func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        Task { await recognizer.prepare() }
    }

    private func open(_ images: [CGDirectDisplayID: CGImage]) {
        let session = OverlaySession<TextAreaView>()
        session.open { screen in
            guard let image = images[screen.displayID] else { return nil }
            let view = TextAreaView(image: image, size: screen.frame.size)
            view.onCancel = { [weak self] in self?.closeSession() }
            view.onConfirm = { [weak self, weak view] in
                guard let self, let part = view?.selectedImage else { return }
                closeSession()
                read(part)
            }
            return (view, image)
        }
        self.session = session
    }

    func read(_ image: CGImage) {
        reading?.cancel()
        closePanel()
        reading = Task {
            let progress = showProgress()
            defer { progress.cancel() }
            do {
                let text = try await recognizer.text(in: image, keepsLineBreaks: settings.keepsLineBreaks)
                // A newer selection replaces this one.
                guard !Task.isCancelled else { return }
                progress.cancel()
                finish(text)
            } catch {
                guard !Task.isCancelled else { return }
                progress.cancel()
                Toast.shared.hide()
                ToolAlert.show("The text could not be read", error.localizedDescription)
            }
            reading = nil
        }
    }

    private func finish(_ text: String) {
        guard !text.isEmpty else { return Toast.shared.show("No text found", icon: .symbol("text.magnifyingglass")) }
        copy(text)
        Toast.shared.show("Text copied", actions: [Toast.Action(title: "Show and Edit") { [weak self] in self?.show(text) }])
    }

    /// Reading normally takes a fraction of a second, so nothing is shown until it takes longer.
    private func showProgress() -> Task<Void, Never> {
        Task {
            for (delay, text) in [(0.4, "Reading text…"), (4, "Reading text… The first time can take a minute.")] {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                Toast.shared.show(text, icon: .progress)
            }
        }
    }

    private func show(_ text: String) {
        closePanel()
        let panel = FloatingPanel(size: CGSize(width: 440, height: 300), minimumSize: CGSize(width: 300, height: 200))
        panel.setContent(TextResultView(text: text) { [weak self] in
            self?.copy($0)
            self?.closePanel()
            Toast.shared.show("Text copied")
        } onClose: { [weak self] in self?.closePanel() })
        panel.onEscape = { [weak self] in self?.closePanel() }
        panel.rememberFrame(key: "text.frame")
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func closeSession() {
        session?.close()
        session = nil
    }

    private func closePanel() {
        panel?.close()
        panel = nil
    }
}

private extension BanglaReader {
    /// Nil when MacCare runs without its app bundle, as with `swift run`.
    static var bundled: BanglaReader? {
        let contents = Bundle.main.bundleURL.appending(path: "Contents")
        return BanglaReader(program: contents.appending(path: "Helpers/BanglaReader"), modelFolder: contents.appending(path: "Resources/BanglaReader"))
    }
}
