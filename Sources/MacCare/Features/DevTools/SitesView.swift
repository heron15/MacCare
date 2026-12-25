// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct SitesView: View {
    @Environment(SiteStore.self) private var store
    @State private var address = ""
    @State private var isInvalid = false

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                HStack {
                    TextField("Address", text: $address, prompt: Text(verbatim: "example.com or https://api.example.com/health"))
                        .labelsHidden().autocorrectionDisabled().onSubmit(add)
                    Button("Add", action: add).disabled(address.isEmpty)
                }
                if isInvalid { ProblemLabel(text: "This is not a web address.") }
            }
            if !store.sites.isEmpty {
                Section { ForEach(store.sites) { SiteRow(site: $0) } }
                Section {
                    Toggle("Check in the background and notify me", isOn: $store.checksInBackground)
                    Picker("Every", selection: $store.minutes) {
                        ForEach([1, 5, 15, 30, 60], id: \.self) { Text("^[\($0) minute](inflect: true)").tag($0) }
                    }
                    .disabled(!store.checksInBackground)
                } footer: {
                    Text("Works while this Mac is awake and online. You get a message after two failed checks, and when a certificate has 14 days or less. MacCare contacts only the addresses in this list.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .overlay {
            if store.sites.isEmpty {
                ContentUnavailableView("No sites yet", systemImage: "globe", description: Text("Add a site or an API address to watch it.")).allowsHitTesting(false)
            }
        }
        .toolbar {
            Button("Check Now", systemImage: "arrow.clockwise") { Task { await store.checkAll() } }.disabled(store.sites.isEmpty || !store.checking.isEmpty)
        }
    }

    private func add() {
        isInvalid = !store.add(address)
        if !isInvalid { address = "" }
    }
}

private struct SiteRow: View {
    let site: Site
    @Environment(SiteStore.self) private var store

    var body: some View {
        let result = store.results[site.id]
        HStack(spacing: Spacing.medium) {
            if let result {
                Image(systemName: result.isUp ? Status.good.symbol : Status.critical.symbol).foregroundStyle(result.isUp ? Status.good.color : Status.critical.color)
            } else {
                Image(systemName: "circle.dotted").foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 2) {
                Link(site.name, destination: site.url).lineLimit(1).truncationMode(.middle)
                Text(detail(result)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if store.checking.contains(site.id) { ProgressView().controlSize(.small) }
            if let time = result?.milliseconds { Text("\(time) ms").monospacedDigit().foregroundStyle(.secondary) }
            if let days = result?.daysOfCertificateLeft() {
                Tag(text: days < 0 ? "Certificate expired" : "Certificate \(days) d").help("When the certificate of this site ends")
            }
            Button("Remove", systemImage: "minus.circle") { store.remove(site) }.labelStyle(.iconOnly).buttonStyle(.borderless).help("Stop watching this site")
        }
    }

    private func detail(_ result: SiteResult?) -> String {
        guard let result else { return "Not checked yet" }
        let time = "Checked at \(result.date.formatted(date: .omitted, time: .shortened))"
        if case let .down(reason) = result.health { return "\(reason) \(time)" }
        return "Works. \(time)"
    }
}
