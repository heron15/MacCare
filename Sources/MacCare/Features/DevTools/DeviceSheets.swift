// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// The live log of a device, with filters.
struct DeviceLogView: View {
    let device: Device
    @Environment(DevicesStore.self) private var devices
    @Environment(DeviceLogStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var store = store
        let apps = devices.apps[device.id] ?? []
        VStack(spacing: 0) {
            HStack(spacing: Spacing.medium) {
                Text("Log of \(device.name)").font(.headline).lineLimit(1)
                Spacer()
                if store.isRunning, !store.isPaused { StatusLabel(text: "Live", status: .good) }
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(Spacing.medium)
            HStack(spacing: Spacing.medium) {
                Picker("App", selection: $store.app) {
                    Text("Everything").tag(DeviceApp?.none)
                    ForEach(apps) { Text($0.name).tag(Optional($0)) }
                }
                .frame(maxWidth: 260)
                Picker("Level", selection: $store.minimumLevel) {
                    ForEach(LogLevel.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .fixedSize()
                TextField("Filter", text: $store.search, prompt: Text("Only lines with this text")).textFieldStyle(.roundedBorder)
            }
            .padding(.horizontal, Spacing.medium)
            .padding(.bottom, Spacing.medium)
            Divider()
            LogTextView(lines: store.shown, generation: store.generation)
                .overlay { if store.shown.isEmpty { emptyState } }
            Divider()
            HStack(spacing: Spacing.medium) {
                if let note = store.note { ProblemLabel(text: note) } else {
                    Text("^[\(store.shown.count) line](inflect: true)").monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Pause", isOn: $store.isPaused).toggleStyle(.button).help("Stop adding lines while you read. Nothing is lost.")
                Button("Clear", action: store.clear)
                CopyButton(title: "Copy All", text: store.shown.isEmpty ? "" : store.text)
            }
            .font(.callout)
            .padding(Spacing.medium)
        }
        .frame(minWidth: 760, idealWidth: 900, minHeight: 480, idealHeight: 600)
        .task(id: device.id) {
            if devices.apps[device.id] == nil { await devices.loadApps(on: device) }
            store.open(device, apps: devices.apps[device.id] ?? [])
        }
        .onDisappear(perform: store.close)
    }

    private var emptyState: some View {
        ContentUnavailableView(
            store.isRunning ? "Waiting for the first line" : "No log", systemImage: "text.alignleft",
            description: Text(store.isRunning ? "Lines appear here as the device writes them." : "")
        )
    }
}

/// Browses the shared storage of an Android device and copies files both ways.
struct DeviceFilesView: View {
    let device: Device
    @Environment(DeviceFilesStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isDropping = false
    @State private var isChoosing = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.medium) {
                Button("Up", systemImage: "chevron.up") { Task { await store.goUp() } }.disabled(!store.canGoUp || store.isBusy).help("The folder above")
                Text(store.folder).font(.system(.callout, design: .monospaced)).lineLimit(1).truncationMode(.head).textSelection(.enabled)
                Spacer()
                Button("Send Files…") { isChoosing = true }.disabled(store.isBusy)
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(Spacing.medium)
            Divider()
            List(store.files) { file in
                HStack(spacing: Spacing.medium) {
                    Image(systemName: file.isFolder ? "folder" : "doc").foregroundStyle(file.isFolder ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)).frame(width: 20)
                    Text(file.name).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: Spacing.small)
                    if !file.isFolder { Text(Format.disk(file.size)).monospacedDigit().foregroundStyle(.secondary) }
                    Button("Save to This Mac", systemImage: "square.and.arrow.down") { Task { await store.save(file) } }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).help("Copy to the Downloads folder of this Mac")
                }
                .contentShape(.rect)
                .onTapGesture(count: 2) { Task { await store.open(file) } }
                .accessibilityAction(named: file.isFolder ? "Open" : "Save to This Mac") { Task { if file.isFolder { await store.open(file) } else { await store.save(file) } } }
            }
            .disabled(store.isBusy)
            .overlay {
                if store.isLoading, store.files.isEmpty {
                    ProgressView()
                } else if store.files.isEmpty, store.problem == nil {
                    ContentUnavailableView("This folder is empty", systemImage: "folder", description: Text("Drop files here to copy them to the device."))
                }
            }
            .background(isDropping ? AnyShapeStyle(.tint.opacity(0.12)) : AnyShapeStyle(.clear))
            .dropDestination(for: URL.self) { urls, _ in
                Task { await store.send(urls) }
                return true
            } isTargeted: { isDropping = $0 }
            Divider()
            HStack(spacing: Spacing.medium) {
                if let activity = store.activity {
                    ProgressView().controlSize(.small)
                    Text(activity).lineLimit(1).truncationMode(.middle)
                } else if let problem = store.problem {
                    ProblemLabel(text: problem)
                } else {
                    Text("Double-click a folder to open it. Drop files here to copy them to the device.").foregroundStyle(.secondary)
                }
                Spacer()
            }
            .font(.callout)
            .padding(Spacing.medium)
        }
        .frame(minWidth: 560, idealWidth: 640, minHeight: 440, idealHeight: 520)
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result { Task { await store.send(urls) } }
        }
        .task(id: device.id) { await store.open(device) }
        .onDisappear(perform: store.close)
    }
}

/// Connects an Android device that is in the same Wi-Fi.
struct WirelessDeviceView: View {
    @Environment(DevicesStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var pairingAddress = ""
    @State private var code = ""

    var body: some View {
        Form {
            Section {
                TextField("Address", text: $address, prompt: Text("192.168.0.5:5555")).autocorrectionDisabled()
                Button("Connect") { Task { if await store.connect(address) { dismiss() } } }
                    .disabled(address.isEmpty || store.isConnecting)
            } header: {
                Text("Connect")
            } footer: {
                Text("On the phone, open Developer options, Wireless debugging. The address is shown under “IP address & Port”. A phone on a cable can switch by itself: choose Use Wi-Fi on its card.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                TextField("Pairing address", text: $pairingAddress, prompt: Text("192.168.0.5:37123")).autocorrectionDisabled()
                TextField("Code", text: $code, prompt: Text("6 digits")).autocorrectionDisabled()
                Button("Pair") { Task { if await store.pair(pairingAddress, code: code) { code = "" } } }
                    .disabled(pairingAddress.isEmpty || code.isEmpty || store.isConnecting)
            } header: {
                Text("First time: pair")
            } footer: {
                Text("Needed once per phone, from Android 11 on. Choose “Pair device with pairing code” on the phone. It shows another port than the one for connecting.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if store.isConnecting { ProgressView().controlSize(.small) }
            if let problem = store.connectionProblem { ProblemLabel(text: problem) }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 430)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        .onDisappear(perform: store.clearConnectionProblem)
    }
}

private extension LogLevel {
    var title: String {
        switch self {
        case .verbose: "Everything"
        case .debug: "Debug and above"
        case .info: "Info and above"
        case .warning: "Warnings and errors"
        case .error: "Errors"
        }
    }
}
