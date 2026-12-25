// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// Shows whether a newer version exists and installs it.
struct UpdateCard: View {
    @Environment(UpdateStore.self) private var updates

    var body: some View {
        Card {
            switch updates.phase {
            case .idle, .upToDate, .checking:
                HStack {
                    Label(updates.phase == .upToDate ? "MacCare is up to date" : "Updates", systemImage: updates.phase == .upToDate ? "checkmark.circle" : "arrow.down.circle")
                    Spacer()
                    if updates.phase == .checking { ProgressView().controlSize(.small) }
                    Button("Check Now") { Task { await updates.check() } }.disabled(updates.phase == .checking)
                }
                if let date = updates.lastCheck {
                    Text("Last checked \(date.formatted(.relative(presentation: .named)))").font(.caption).foregroundStyle(.secondary)
                }
            case let .available(release):
                available(release)
            case let .installing(_, progress):
                Label(progress < 1 ? "Downloading…" : "Installing…", systemImage: "arrow.down.circle")
                ProgressView(value: progress)
                Text("MacCare opens again by itself.").font(.caption).foregroundStyle(.secondary)
            case let .failed(message):
                ProblemLabel(text: message)
                HStack {
                    Button("Try Again") { Task { await updates.check() } }
                    Link("Open the Download Page", destination: AppInfo.project.appending(path: "releases/latest"))
                }
            }
        }
    }

    @ViewBuilder
    private func available(_ release: AppRelease) -> some View {
        HStack {
            Label("Version \(release.version.description) is available", systemImage: "arrow.down.circle.fill").font(.headline)
            Spacer()
            if release.canInstallItself, updates.obstacle == nil {
                Button("Install and Reopen") { Task { await updates.install() } }.buttonStyle(.borderedProminent)
            } else {
                Link("Download", destination: release.page)
            }
        }
        if release.canInstallItself, let obstacle = updates.obstacle { Text(obstacle).font(.caption).foregroundStyle(.secondary) }
        if !release.notes.isEmpty {
            DisclosureGroup("What's new") {
                ScrollView {
                    Text(Self.formatted(release.notes)).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }
                .frame(maxHeight: 180)
            }
        }
        Text("The download is checked against the developer's signature before anything is replaced. macOS may ask for permissions such as Screen Recording again.")
            .font(.caption).foregroundStyle(.secondary)
    }

    /// Release notes are Markdown. Line breaks are kept, so lists stay lists.
    private static func formatted(_ notes: String) -> AttributedString {
        (try? AttributedString(markdown: notes, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(notes)
    }
}
