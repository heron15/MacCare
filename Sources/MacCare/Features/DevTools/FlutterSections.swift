// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// Everything to run and release a Flutter app. Part of its page in Projects.
struct FlutterSections: View {
    let package: ProjectPackage
    @Environment(FlutterReleaseStore.self) private var store
    /// Looked for by the page.
    @Environment(DevicesStore.self) private var devices
    @Environment(AppRouter.self) private var router
    @Environment(ShelfStore.self) private var shelf
    /// Nil lets Flutter choose.
    @State private var targetID: FlutterTarget.ID?
    @State private var showsAllFiles = false

    private static let recentFiles = 3

    var body: some View {
        Section {
            run
            build
            files
            version
            if let problem = store.problem { ProblemLabel(text: problem) }
        }
        Section {
            if let id = store.info.androidID { CopyRow(title: "Android ID", value: id) }
            if let id = store.info.iosID { CopyRow(title: "iOS ID", value: id) }
            keys
        }
    }

    // MARK: - Run and build

    private var targets: [FlutterTarget] { devices.list.devices.compactMap(FlutterTarget.init) + store.info.localTargets }

    private var run: some View {
        let target = targets.first { $0.id == targetID }
        return LabeledContent("Run") {
            HStack(spacing: Spacing.small) {
                Menu(target?.name ?? "Any device") {
                    Picker("Device", selection: Binding(get: { target?.id }, set: { targetID = $0 })) {
                        Text("Any device").tag(FlutterTarget.ID?.none)
                        ForEach(targets) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    Divider()
                    Button("Start a Simulator or Phone…") { router.open(.devTool(.devices)) }
                }
                .fixedSize()
                Button("Run", systemImage: "play.fill") {
                    Terminal.open(at: package.path, command: target?.command ?? FlutterTarget.automaticCommand)
                }
                .buttonStyle(.borderedProminent)
                .help("Runs in Terminal. Press r there to reload and q to stop.")
            }
        }
    }

    private var build: some View {
        LabeledContent("Build") {
            HStack(spacing: Spacing.small) {
                ForEach(FlutterArtifact.Kind.allCases, id: \.self) { kind in
                    Button(kind.title) { store.build(kind) }.help("\(kind.purpose). Runs “\(kind.command)” in Terminal.")
                }
            }
        }
    }

    /// Finished builds, newest first. Several of a kind are possible, such as one APK per processor.
    @ViewBuilder
    private var files: some View {
        let all = store.info.artifacts
        ForEach(showsAllFiles ? all : Array(all.prefix(Self.recentFiles))) { BuildFileRow(artifact: $0, shelf: shelf) }
        if all.count > Self.recentFiles {
            Button(showsAllFiles ? "Show Fewer" : "Show All \(all.count) Files") { showsAllFiles.toggle() }.buttonStyle(.link)
        }
    }

    @ViewBuilder
    private var version: some View {
        if let version = store.info.version {
            LabeledContent("Version") {
                HStack(spacing: Spacing.small) {
                    Text(version.description).monospacedDigit().textSelection(.enabled)
                    Menu("Raise") {
                        ForEach(PubspecVersion.Part.allCases.reversed(), id: \.self) { part in
                            Button("\(part.title): \(version.raised(part).description)") { Task { await store.raise(part) } }
                        }
                    }
                    .fixedSize()
                    .help("Changes only the version line in pubspec.yaml. The number after the plus always goes up, because the stores refuse one they have seen.")
                }
            }
        } else {
            LabeledContent("Version", value: "Must look like 1.0.0+1 in pubspec.yaml")
        }
    }

    // MARK: - Keys

    @ViewBuilder
    private var keys: some View {
        ForEach(store.keys) { key in
            CopyRow(title: "\(key.kind.title) SHA-1", value: key.sha1)
            CopyRow(title: "\(key.kind.title) SHA-256", value: key.sha256)
        }
        if let problem = store.keyProblem { ProblemLabel(text: problem) }
        if store.keys.isEmpty {
            LabeledContent("SHA keys") {
                if store.isReadingKeys {
                    ProgressView().controlSize(.small)
                } else if store.canReadKeys {
                    Button("Show") { Task { await store.readKeys() } }
                        .help("Firebase and Google sign-in ask for these. The password in android/key.properties is only handed to Java's keytool and is not kept.")
                } else {
                    Text("Needs Android Studio or Java")
                }
            }
        }
    }
}

/// A finished build that can be dragged anywhere.
private struct BuildFileRow: View {
    let artifact: FlutterArtifact
    let shelf: ShelfStore

    var body: some View {
        let file = URL(fileURLWithPath: artifact.path)
        HStack(spacing: Spacing.small) {
            HStack(spacing: Spacing.small) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: artifact.path)).resizable().frame(width: 20, height: 20)
                Text(file.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: Spacing.small)
                Text("\(Format.disk(artifact.size)) · \(artifact.date.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))")
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).layoutPriority(1)
            }
            .contentShape(.rect)
            // A copy, so the build stays where Flutter put it.
            .overlay { FileDragSource(files: [file], mode: .copy, shelf: shelf) }
            .help("Drag it to any app or folder. Shake it to open the File Shelf.")
            FinderButton(file: file)
        }
    }
}

/// A value that is mostly copied, such as an ID or a fingerprint.
private struct CopyRow: View {
    let title: String
    let value: String

    var body: some View {
        LabeledContent(title) {
            HStack {
                Text(value).font(.system(.callout, design: .monospaced)).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                CopyButton(text: value).labelStyle(.iconOnly).buttonStyle(.borderless)
            }
        }
    }
}

private extension PubspecVersion.Part {
    var title: String {
        switch self {
        case .major: "Major"
        case .minor: "Minor"
        case .patch: "Patch"
        case .build: "Build only"
        }
    }
}

private extension FlutterArtifact.Kind {
    var title: String {
        switch self {
        case .apk: "APK"
        case .appBundle: "App Bundle"
        case .ipa: "IPA"
        }
    }

    var purpose: String {
        switch self {
        case .apk: "To share or test"
        case .appBundle: "For Google Play"
        case .ipa: "For the App Store"
        }
    }
}

private extension SigningKey.Kind {
    var title: String { self == .debug ? "Debug" : "Release" }
}
