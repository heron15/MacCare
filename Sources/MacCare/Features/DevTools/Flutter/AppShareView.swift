// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// Builds the app and shows the code a phone scans to download it.
struct AppShareView: View {
    let package: ProjectPackage
    let info: FlutterProjectInfo
    @Environment(AppShareStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var isMine: Bool { store.folder == package.path }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text("Install \(info.name ?? package.name) by QR code").font(.title3.weight(.semibold))
            if isMine, store.isSharing { code } else { introduction }
            options
            if isMine, let problem = store.problem { ProblemLabel(text: problem) }
            if isMine, store.isBuilding {
                HStack(spacing: Spacing.small) {
                    ProgressView().controlSize(.small)
                    Text(store.progress).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                }
                .font(.callout)
            }
            Divider()
            buttons
        }
        .padding(Spacing.large)
        .frame(width: 460)
    }

    @ViewBuilder
    private var introduction: some View {
        Text("MacCare builds a release APK and shows a code. An Android phone that scans it downloads and installs the app. Developer options are not needed.")
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(.secondary)
        if !isMine, store.isSharing || store.isBuilding, let folder = store.folder {
            ProblemLabel(text: "\((folder as NSString).lastPathComponent) is shared right now. That ends when you share this app.")
        }
    }

    // MARK: - Options

    private var options: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: Spacing.small) {
            Picker("Reach", selection: $store.options.reach) {
                Text("Same Wi-Fi").tag(AppShareStore.Reach.wifi)
                Text("Anywhere").tag(AppShareStore.Reach.anywhere)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(store.options.reach == .wifi
                ? "The app goes straight from this Mac to the phone. It uses no internet."
                : "Works with mobile data too. The app goes through Cloudflare, and anyone who has the link can download it.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle("Also for old 32-bit phones", isOn: $store.options.includes32Bit)
                .help("Makes the file larger. Applies to the next build.")
                .disabled(store.isBuilding)
        }
    }

    // MARK: - Code

    @ViewBuilder
    private var code: some View {
        VStack(spacing: Spacing.small) {
            if let link = store.link {
                QRCodeView(text: link).frame(width: 210, height: 210)
                HStack {
                    Text(link).font(.callout).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                    CopyButton(text: link).labelStyle(.iconOnly).buttonStyle(.borderless)
                }
            } else if let problem = store.linkProblem {
                VStack(spacing: Spacing.medium) {
                    ProblemLabel(text: problem)
                    Button("Try Again", action: store.retry)
                }
                .frame(height: 210)
            } else {
                ProgressView("Creating the link…").frame(height: 210)
            }
        }
        .frame(maxWidth: .infinity)
        if let app = store.app {
            Text("Version \(app.version) · \(Format.disk(app.size)) · built \(app.date.formatted(date: .omitted, time: .shortened)) · ^[\(store.downloads) download](inflect: true)")
                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
        }
        if let ends = store.ends {
            HStack {
                Text("Ends at \(ends.formatted(date: .omitted, time: .shortened)), or when MacCare quits. This Mac must stay awake.")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("2 More Hours", action: store.extend)
            }
            .font(.caption).foregroundStyle(.secondary).controlSize(.small)
        }
        Text("If the phone has this app from Google Play, Android may refuse this one. Remove the app from the phone first, which also deletes its data.")
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Buttons

    private var buttons: some View {
        HStack(spacing: Spacing.small) {
            if isMine, store.isSharing { Button("Stop Sharing", role: .destructive, action: store.stop) }
            Spacer()
            Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            if isMine, store.isBuilding {
                Button("Cancel Build", action: store.cancelBuild)
            } else {
                if !(isMine && store.isSharing), let apk = info.artifacts.first(where: { $0.kind == .apk }) {
                    Button("Share Last Build") { Task { await store.share(apk, of: package.path, info: info) } }
                        .help("Built \(apk.date.formatted(.relative(presentation: .named)))")
                }
                Button(isMine && store.isSharing ? "Build Again" : "Build & Share") { store.build(package.path, info: info) }
                    .buttonStyle(.borderedProminent)
                    .help(isMine && store.isSharing ? "The code stays the same and offers the new build" : "")
            }
        }
    }
}
