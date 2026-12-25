// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct WebhooksView: View {
    @Environment(WebhookStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            controls.padding(Spacing.medium)
            Divider()
            if store.requests.isEmpty { emptyState } else { requests }
        }
        .toolbar { Button("Clear", systemImage: "trash", action: store.clear).disabled(store.requests.isEmpty).help("Remove all requests from the list") }
    }

    private var controls: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(spacing: Spacing.medium) {
                LabeledContent("Port") {
                    TextField("Port", value: $store.port, format: .number.grouping(.never)).labelsHidden().textFieldStyle(.roundedBorder).frame(width: 70)
                }
                Picker("Answer", selection: $store.status) {
                    ForEach([200, 201, 204, 400, 401, 404, 500, 503], id: \.self) { Text(String($0)).tag($0) }
                }
                .fixedSize()
            }
            .disabled(store.isRunning)
            HStack(spacing: Spacing.medium) {
                if store.isRunning {
                    Button("Stop", action: store.stop)
                    Text(store.address).monospaced().textSelection(.enabled).lineLimit(1)
                    CopyButton(text: store.address).labelStyle(.iconOnly).buttonStyle(.borderless)
                    StatusLabel(text: "Listening", status: .good)
                    ShareLinkButton(port: store.port).labelStyle(.titleAndIcon).buttonStyle(.borderless)
                } else {
                    Button("Start", action: store.start).buttonStyle(.borderedProminent).disabled(!store.isPortValid)
                    if !store.isPortValid { Text("Choose a port from 1024 to 65535.").font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }
            if let problem = store.problem { ProblemLabel(text: problem) }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(store.isRunning ? "Waiting for the first request" : "Catch requests on this Mac", systemImage: "tray.and.arrow.down")
        } description: {
            Text(store.isRunning
                ? "Send anything to \(store.address). For a service on the internet, such as Stripe, choose Share on the Internet."
                : "Any program on this Mac can send requests here. For a service on the internet, such as Stripe, start it and then share it on the internet.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var requests: some View {
        @Bindable var store = store
        return AdaptivePair {
            List(store.requests, selection: $store.selection) { request in
                HStack {
                    Text(request.method).font(.caption.weight(.semibold).monospaced()).frame(width: 54, alignment: .leading)
                    Text(request.path).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text(request.date.formatted(date: .omitted, time: .standard)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                .tag(request.id)
            }
            .clipShape(.rect(cornerRadius: 8))
        } second: {
            if let request = store.selected { WebhookDetail(request: request, address: store.address) } else {
                ContentUnavailableView("Select a request", systemImage: "tray")
            }
        }
        .padding(Spacing.medium)
    }
}

private struct WebhookDetail: View {
    let request: WebhookRequest
    let address: String
    @State private var bodyText = ""

    var body: some View {
        VStack(spacing: Spacing.medium) {
            CodePane(title: "Body", text: .constant(bodyText), hint: "Empty", isEditable: false) {
                CopyButton(text: bodyText)
                CopyButton(title: "Copy as cURL", text: request.curl(baseURL: address))
            }
            CodePane(title: "Headers", text: .constant(headerText), isEditable: false) { CopyButton(text: headerText) }.frame(maxHeight: 180)
        }
        // Laying out a large body takes time, so it happens once per request.
        .task(id: request.id) {
            let request = request
            bodyText = (try? await inBackground { request.bodyText ?? "\(request.body.count) bytes that are not text" }) ?? ""
        }
    }

    private var headerText: String { request.headers.map { "\($0.name): \($0.value)" }.joined(separator: "\n") }
}
