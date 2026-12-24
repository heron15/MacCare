import MacCareCore
import SwiftUI

/// Window with everything to choose before recording.
struct RecorderSetupView: View {
    @Environment(RecorderStore.self) private var recorder

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Record Screen").font(.headline)
                Spacer()
                Button("Close", systemImage: "xmark") { recorder.closeSetup() }.labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            .padding([.horizontal, .top], Spacing.large)
            Form { RecorderOptionsForm() }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .frame(height: 480)
            Button { recorder.start() } label: {
                Label("Start Recording", systemImage: "record.circle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.red)
            .keyboardShortcut(.defaultAction)
            .padding([.horizontal, .bottom], Spacing.large)
        }
        .frame(width: 400)
        .panelBackground()
    }
}

/// Recording options, used in the setup window and on the tool page.
struct RecorderOptionsForm: View {
    @Environment(RecorderStore.self) private var recorder

    var body: some View {
        @Bindable var recorder = recorder
        Section("Picture") {
            Picker("Screen", selection: screenBinding) {
                ForEach(NSScreen.screens, id: \.displayID) { Text($0.localizedName).tag(UInt32?.some($0.displayID)) }
            }
            LabeledContent("Area") {
                HStack {
                    if recorder.options.visibleArea != nil {
                        sizeField("Width", \.width)
                        Text("×")
                        sizeField("Height", \.height)
                        Button("Full Screen") { recorder.options.area = nil }
                    } else {
                        Text("Full screen").foregroundStyle(.secondary)
                    }
                    Button("Select…") { recorder.chooseArea() }
                }
            }
            Picker("Resolution", selection: $recorder.options.resolution) {
                ForEach(RecorderOptions.Resolution.allCases) { Text($0.title).tag($0) }
            }
            Picker("Frames per second", selection: $recorder.options.frameRate) {
                ForEach([24, 30, 60], id: \.self) { Text("\($0)").tag($0) }
            }
            Picker("Format", selection: $recorder.options.codec) {
                Text("H.264, plays everywhere").tag(VideoCodec.h264)
                Text("HEVC, smaller files").tag(VideoCodec.hevc)
            }
            Toggle("Show the pointer", isOn: $recorder.options.showsCursor)
        }
        Section("Sound") {
            Picker("Microphone", selection: $recorder.options.microphoneID) {
                Text("Off").tag(String?.none)
                ForEach(CaptureDevices.microphones, id: \.uniqueID) { Text($0.localizedName).tag(String?.some($0.uniqueID)) }
            }
            Toggle("Reduce background noise", isOn: $recorder.options.reducesNoise).disabled(recorder.options.microphoneID == nil)
            Toggle("Record computer sound", isOn: $recorder.options.recordsSystemAudio)
        }
        Section("Camera") {
            Picker("Camera", selection: $recorder.options.cameraID) {
                Text("Off").tag(String?.none)
                ForEach(CaptureDevices.cameras, id: \.uniqueID) { Text($0.localizedName).tag(String?.some($0.uniqueID)) }
            }
            if recorder.options.cameraID != nil {
                Picker("Shape", selection: $recorder.options.cameraShape) {
                    ForEach(RecorderOptions.CameraShape.allCases) { Text($0.title).tag($0) }
                }
                Picker("Size", selection: $recorder.options.cameraSize) {
                    ForEach(RecorderOptions.CameraSize.allCases) { Text($0.title).tag($0) }
                }
                Picker("Position", selection: $recorder.options.cameraCorner) {
                    ForEach(RecorderOptions.Corner.allCases) { Text($0.title).tag($0) }
                }
            }
        }
        Section("Output") {
            FolderSetting(title: "Save in", path: $recorder.options.folder)
            Picker("Countdown", selection: $recorder.options.countdown) {
                Text("None").tag(0)
                ForEach([3, 5, 10], id: \.self) { Text("\($0) seconds").tag($0) }
            }
        }
    }

    /// An area belongs to one screen, so changing the screen resets it.
    private var screenBinding: Binding<UInt32?> {
        Binding(get: { recorder.options.screen.displayID }, set: {
            recorder.options.area = nil
            recorder.options.displayID = $0
        })
    }

    private func sizeField(_ title: String, _ dimension: WritableKeyPath<CGSize, CGFloat>) -> some View {
        TextField(title, value: Binding(
            get: { Int(recorder.options.visibleArea?.size[keyPath: dimension] ?? 0) },
            set: { newValue in
                guard var area = recorder.options.visibleArea else { return }
                let screen = recorder.options.screen.frame.size
                area.size[keyPath: dimension] = min(max(CGFloat(newValue), 16), screen[keyPath: dimension])
                // Growing past the edge moves the area back onto the screen.
                area.origin.x = min(area.minX, screen.width - area.width)
                area.origin.y = min(area.minY, screen.height - area.height)
                recorder.options.area = area
            }
        ), format: .number.grouping(.never))
        .labelsHidden()
        .multilineTextAlignment(.trailing)
        .frame(width: 52)
    }
}

/// Small bar shown while recording. It does not appear in the video.
struct RecorderControlView: View {
    @Environment(RecorderStore.self) private var recorder

    var body: some View {
        HStack(spacing: Spacing.medium) {
            switch recorder.phase {
            case let .countingDown(seconds):
                Text("Recording in \(seconds)…").monospacedDigit()
                Button("Cancel") { recorder.cancelCountdown() }
            case .saving, .idle:
                ProgressView().controlSize(.small)
                Text("Saving…")
            case .recording, .paused:
                Image(systemName: recorder.phase == .paused ? "pause.fill" : "record.circle.fill")
                    .foregroundStyle(recorder.phase == .paused ? Color.secondary : .red)
                Text(Format.clock(recorder.elapsed)).monospacedDigit()
                Button(
                    recorder.phase == .paused ? "Resume" : "Pause",
                    systemImage: recorder.phase == .paused ? "play.fill" : "pause.fill"
                ) { recorder.pauseOrResume() }
                .labelStyle(.iconOnly)
                Button("Stop", systemImage: "stop.fill") { Task { await recorder.stop() } }
                    .labelStyle(.titleAndIcon)
                    .tint(.red)
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(width: 220, height: 44)
        .panelBackground()
    }
}
