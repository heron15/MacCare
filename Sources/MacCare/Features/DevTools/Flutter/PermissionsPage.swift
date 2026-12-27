// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// Turns Android permissions on and off without looking up their names.
struct PermissionsPage: View {
    @Environment(FlutterCodeStore.self) private var store
    @State private var search = ""

    var body: some View {
        if let present = store.permissions {
            let names = Set(present.map(\.name))
            VStack(spacing: 0) {
                PageSearchField(prompt: "Camera, location, or a name such as USE_EXACT_ALARM", text: $search)
                    .padding(.horizontal, Spacing.medium)
                    .padding(.vertical, 8)
                Divider()
                Form {
                    section("In the app", present.filter(matches), isOn: true)
                    section("Not in the app", AndroidPermission.common.filter { !names.contains($0.name) && matches($0) }, isOn: false)
                    if let name = customName, !names.contains(where: { $0.hasSuffix("." + name) }), !AndroidPermission.common.contains(where: { $0.shortName == name }) {
                        Section {
                            LabeledContent(name) { Button("Add") { set(name, true) } }
                        }
                    }
                }
                .formStyle(.grouped)
            }
            .bottomBar {
                Text("Changes android/app/src/main/AndroidManifest.xml. Packages can add more of their own.").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
        } else {
            ContentUnavailableView("No Android part", systemImage: "lock.shield", description: Text("This project has no android folder."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ permissions: [AndroidPermission], isOn: Bool) -> some View {
        if !permissions.isEmpty {
            Section(title) {
                ForEach(permissions) { permission in
                    Toggle(isOn: Binding(get: { isOn }, set: { set(permission.name, $0) })) {
                        Text(permission.title.isEmpty ? permission.shortName : permission.title)
                        if !permission.title.isEmpty { Text(permission.shortName) }
                    }
                    .help(permission.name)
                    .disabled(store.isWorking)
                }
            }
        }
    }

    private func matches(_ permission: AndroidPermission) -> Bool {
        search.isEmpty || permission.title.localizedCaseInsensitiveContains(search) || permission.name.localizedCaseInsensitiveContains(search.replacingOccurrences(of: " ", with: "_"))
    }

    /// Only a text in the form of a permission is offered.
    private var customName: String? {
        let name = search.trimmingCharacters(in: .whitespaces)
        return name.wholeMatch(of: /[A-Z][A-Z0-9]*(_[A-Z0-9]+)+/) != nil ? name : nil
    }

    private func set(_ name: String, _ isOn: Bool) { Task { await store.setPermission(name, isOn: isOn) } }
}
