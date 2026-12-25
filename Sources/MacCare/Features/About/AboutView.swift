// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

struct AboutView: View {
    @Environment(UpdateStore.self) private var updates

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.medium) {
                app
                if updates.isSupported { UpdateCard() }
                Card { developer }
                Card { links }
                footer
            }
            .frame(maxWidth: 560)
            .padding(Spacing.large)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle(AppSection.about.title)
    }

    private var app: some View {
        VStack(spacing: Spacing.small) {
            LogoView(size: 64)
            Text(AppInfo.name).font(.title.weight(.semibold))
            if let version = AppInfo.version {
                Text("Version \(version)").font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Text(AppInfo.summary).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
    }

    private var developer: some View {
        HStack(alignment: .top, spacing: Spacing.large) {
            DeveloperPhoto()
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Made by").font(.caption).foregroundStyle(.secondary)
                Text(AppInfo.Developer.name).font(.title2.weight(.semibold)).textSelection(.enabled)
                Text(AppInfo.Developer.role).foregroundStyle(.secondary)
                Text(AppInfo.Developer.about).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Link("GitHub", destination: AppInfo.Developer.gitHub).help(AppInfo.Developer.gitHub.absoluteString)
                    Link("LinkedIn", destination: AppInfo.Developer.linkedIn).help(AppInfo.Developer.linkedIn.absoluteString)
                }
                .buttonStyle(.bordered)
                .padding(.top, Spacing.small)
            }
        }
        .padding(Spacing.small)
    }

    private var links: some View {
        VStack(spacing: Spacing.small) {
            AboutLink(title: "Source code", symbol: "chevron.left.forwardslash.chevron.right", url: AppInfo.project)
            Divider()
            AboutLink(title: "What's new", symbol: "sparkles", url: AppInfo.changelog)
            Divider()
            AboutLink(title: "Report a problem or share an idea", symbol: "exclamationmark.bubble", url: AppInfo.issues)
            Divider()
            AboutLink(title: "License", symbol: "doc.text", url: AppInfo.license)
        }
    }

    private var footer: some View {
        VStack(spacing: 2) {
            Text(AppInfo.copyright)
            Text("Free software under the GNU GPL v3, without any warranty.")
            Text("Reads Bangla with Tesseract and Leptonica.")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

private struct DeveloperPhoto: View {
    var body: some View {
        Group {
            if let photo = AppInfo.Developer.photo {
                Image(nsImage: photo).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.tertiary)
            }
        }
        .frame(width: 104, height: 104)
        .clipShape(.circle)
        .overlay { Circle().strokeBorder(.separator) }
        .accessibilityLabel("Photo of \(AppInfo.Developer.name)")
    }
}

private struct AboutLink: View {
    let title: String
    let symbol: String
    let url: URL

    var body: some View {
        Link(destination: url) {
            HStack {
                Image(systemName: symbol).frame(width: 22).foregroundStyle(.secondary)
                Text(title)
                Spacer()
                Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(url.absoluteString)
    }
}

/// Opens the About page from the MacCare menu instead of the small standard window.
struct AboutCommands: Commands {
    let router: AppRouter
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About \(AppInfo.name)") {
                router.section = .about
                openWindow(id: WindowID.main)
            }
        }
    }
}
