// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// The pages of a Flutter app that read and change its files.
struct FlutterCodePage: View {
    let package: ProjectPackage
    @Environment(FlutterCodeStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            if let problem = store.problem {
                ProblemLabel(text: problem).padding(Spacing.medium).frame(maxWidth: .infinity, alignment: .leading)
            }
            if store.hasLoaded {
                switch store.page {
                case .run: EmptyView()
                case .assets: AssetsPage()
                case .colors: ColorsPage()
                case .packages: PackagesPage()
                case .permissions: PermissionsPage()
                }
            } else {
                ProgressView("Reading the code…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { await store.watch(package.path) }
    }
}

/// Search field that stays with its page. The one in the toolbar looks for projects.
struct PageSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(prompt, text: $text).textFieldStyle(.plain)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 7))
    }
}
