// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

struct AwakeView: View {
    @Environment(AwakeStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                HStack(spacing: Spacing.medium) {
                    Image(systemName: store.isActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.largeTitle).foregroundStyle(store.isActive ? AnyShapeStyle(.brown) : AnyShapeStyle(.secondary)).frame(width: 50)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isActive ? "Your Mac stays awake" : "Your Mac sleeps as usual").font(.headline)
                        AwakeTime().foregroundStyle(.secondary)
                    }
                    Spacer()
                    if store.isActive { Button("Turn Off", action: store.stop) }
                }
                .padding(.vertical, Spacing.small)
                if let problem = store.problem { ProblemLabel(text: problem) }
            }
            Section("Keep awake for") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: Spacing.small) {
                    choice("30 minutes", .seconds(30 * 60))
                    choice("1 hour", .seconds(3600))
                    choice("2 hours", .seconds(2 * 3600))
                    choice("5 hours", .seconds(5 * 3600))
                    choice("Until I stop it", nil)
                }
                .padding(.vertical, 2)
            }
            Section {
                Toggle("Also keep the display on", isOn: $store.keepsDisplayOn)
            } footer: {
                Text("A laptop still sleeps when you close its lid. On battery this uses more power.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func choice(_ title: String, _ duration: Duration?) -> some View {
        Button { store.start(for: duration) } label: { Text(title).frame(maxWidth: .infinity) }.controlSize(.large)
    }
}

/// When it ends. Also shown in the menu bar window.
struct AwakeTime: View {
    @Environment(AwakeStore.self) private var store

    var body: some View {
        if let end = store.end {
            Text("Until \(end.formatted(date: .omitted, time: .shortened))")
        } else {
            Text(store.isActive ? "Until you turn it off" : "Choose how long it should stay awake.")
        }
    }
}
