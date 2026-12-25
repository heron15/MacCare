// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

struct SettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(UpdateStore.self) private var updates
    @State private var isChoosingFolder = false

    var body: some View {
        @Bindable var settings = settings
        @Bindable var updates = updates
        Form {
            Section {
                Toggle("Open at login", isOn: Binding(get: { settings.launchAtLogin }, set: settings.setLaunchAtLogin))
                Toggle("Keep running in the menu bar after ⌘Q", isOn: $settings.staysInMenuBar)
            } header: {
                Text("General")
            } footer: {
                Text("To stop MacCare completely, choose Quit in its menu bar window.").font(.caption).foregroundStyle(.secondary)
            }
            if updates.isSupported {
                Section {
                    Toggle("Look for a new version once a day", isOn: $updates.checksAutomatically)
                } header: {
                    Text("Updates")
                } footer: {
                    Text("MacCare asks GitHub for the newest version and sends nothing about you. A new version is only installed when you choose it on the About page.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                Toggle("Notify me when something keeps using a lot of CPU", isOn: $settings.alertsEnabled)
                Picker("CPU above", selection: $settings.alertThreshold) {
                    ForEach([50.0, 100, 200, 400], id: \.self) { Text(Format.cpu($0)).tag($0) }
                }
                .disabled(!settings.alertsEnabled)
                Picker("For at least", selection: $settings.alertMinutes) {
                    ForEach([1, 3, 5, 10], id: \.self) { Text("^[\($0) minute](inflect: true)").tag($0) }
                }
                .disabled(!settings.alertsEnabled)
            } header: {
                Text("Alerts")
            } footer: {
                Text("100% means one processor core is fully used.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                ForEach(settings.projectRoots, id: \.self) { path in
                    HStack {
                        Text(Format.homeRelative(path))
                        Spacer()
                        Button("Remove", systemImage: "minus.circle") { settings.removeProjectRoot(path) }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    }
                }
                Button("Add Folder…") { isChoosingFolder = true }
            } header: {
                Text("Project folders")
            } footer: {
                Text("Storage scans and Dev Tools look here for your projects. Removing a folder from this list does not delete it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let error = settings.errorMessage {
                Text(error).foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 620)
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            if case let .success(url) = result { settings.addProjectRoot(url) }
        }
    }
}
