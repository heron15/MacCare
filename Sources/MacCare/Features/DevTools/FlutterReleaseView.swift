// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct FlutterReleaseView: View {
    @Environment(FlutterReleaseStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            if !store.apps.isEmpty {
                Section {
                    Picker("App", selection: $store.selection) {
                        ForEach(store.apps) { Text($0.name).tag($0.path) }
                    }
                    if let app = store.selected {
                        LabeledContent("Folder") {
                            Text(Format.homeRelative(app.path)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
                version
                builds
                identifiers
                keys
            }
        }
        .formStyle(.grouped)
        .overlay {
            if !store.hasLoaded {
                ProgressView("Looking for Flutter apps…")
            } else if store.apps.isEmpty {
                ContentUnavailableView {
                    Label("No Flutter apps found", systemImage: "iphone")
                } description: {
                    Text(store.hasFolders ? "The folders in Settings contain no project with a pubspec.yaml." : "Add the folder that contains your projects.")
                } actions: {
                    SettingsLink { Text("Choose Folders…") }
                }
            }
        }
        .task { await store.watch() }
    }

    private var version: some View {
        Section {
            if let version = store.info.version {
                LabeledContent("Now") { Text(version.description).monospacedDigit().textSelection(.enabled) }
                LabeledContent("Raise to") {
                    HStack {
                        ForEach(PubspecVersion.Part.allCases, id: \.self) { part in
                            Button(version.raised(part).description) { Task { await store.raise(part) } }.help(part.help)
                        }
                    }
                    .monospacedDigit()
                }
            } else {
                Text("The version in pubspec.yaml must look like 1.0.0+1.").foregroundStyle(.secondary)
            }
            if let problem = store.problem { ProblemLabel(text: problem) }
        } header: {
            Text("Version")
        } footer: {
            Text("Changes only the version line in pubspec.yaml. The number after the plus goes up every time, because the stores refuse a build number they have seen.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var builds: some View {
        Section {
            LabeledContent("Build") {
                HStack {
                    ForEach(FlutterArtifact.Kind.allCases, id: \.self) { kind in
                        Button(kind.title) { store.build(kind) }.help(kind.command)
                    }
                }
            }
            if store.info.artifacts.isEmpty {
                Text("Finished release builds appear here.").foregroundStyle(.secondary)
            }
            ForEach(store.info.artifacts) { artifact in
                LabeledContent {
                    HStack {
                        Text(artifact.date.formatted(.relative(presentation: .named))).foregroundStyle(.secondary)
                        Text(Format.disk(artifact.size)).monospacedDigit().frame(minWidth: 70, alignment: .trailing)
                        FinderButton(file: URL(fileURLWithPath: artifact.path))
                    }
                } label: {
                    Text((artifact.path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                }
            }
        } header: {
            Text("Release builds")
        } footer: {
            Text("Builds run in Terminal, so you see what Flutter says.").font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var identifiers: some View {
        if store.info.androidID != nil || store.info.iosID != nil {
            Section("App IDs") {
                if let id = store.info.androidID { CopyRow(title: "Android", value: id) }
                if let id = store.info.iosID { CopyRow(title: "iOS", value: id) }
            }
        }
    }

    private var keys: some View {
        Section {
            ForEach(store.keys) { key in
                CopyRow(title: "\(key.kind.title) SHA-1", value: key.sha1)
                CopyRow(title: "\(key.kind.title) SHA-256", value: key.sha256)
            }
            if let problem = store.keyProblem { ProblemLabel(text: problem) }
            HStack {
                Button(store.keys.isEmpty ? "Show Fingerprints" : "Read Again") { Task { await store.readKeys() } }
                    .disabled(store.isReadingKeys || !store.canReadKeys)
                if store.isReadingKeys { ProgressView().controlSize(.small) }
            }
        } header: {
            Text("Android signing keys")
        } footer: {
            Text(store.canReadKeys
                ? "Firebase and Google sign-in ask for these. The release key is found through android/key.properties. Its password is only handed to Java's keytool and is not kept."
                : "Install Android Studio or Java to read the fingerprints.")
                .font(.caption).foregroundStyle(.secondary)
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
    var help: String {
        switch self {
        case .major: "A big change that breaks with the past"
        case .minor: "New features"
        case .patch: "Fixes"
        case .build: "The same version, uploaded again"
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
}

private extension SigningKey.Kind {
    var title: String { self == .debug ? "Debug" : "Release" }
}
