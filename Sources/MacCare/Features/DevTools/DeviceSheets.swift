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

/// Connects an Android phone that is in the same Wi-Fi: once with a QR code, and from then on by itself.
struct WirelessDeviceView: View {
    @Environment(DevicesStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var pairingAddress = ""
    @State private var code = ""
    @State private var showsAddresses = false

    var body: some View {
        Form {
            Section {
                HStack(alignment: .top, spacing: Spacing.large) {
                    Group {
                        if store.isConnecting {
                            ProgressView("Connecting…")
                        } else if let code = store.pairingCode {
                            QRCodeView(text: code.text)
                        } else {
                            ProgressView()
                        }
                    }
                    .frame(width: 170, height: 170)
                    VStack(alignment: .leading, spacing: Spacing.medium) {
                        step("hammer", "Open Settings, About phone, and tap Build number seven times. This turns on Developer options.")
                        step("wifi", "In Developer options, turn on Wireless debugging. The phone must be in the same Wi-Fi as this Mac.")
                        step("qrcode.viewfinder", "Tap the words Wireless debugging, then Pair device with QR code, and scan this one.")
                    }
                }
                if let problem = store.connectionProblem { ProblemLabel(text: problem) }
            } header: {
                Text("Once per phone")
            } footer: {
                Text("Needs Android 11 or later. Afterwards the phone connects by itself. If it does not, for example after it restarted, turn Wireless debugging on again. On Xiaomi phones, also turn on USB debugging (Security settings) to control the screen from this Mac.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                DisclosureGroup("Connect with an address instead", isExpanded: $showsAddresses) {
                    TextField("Pairing address", text: $pairingAddress, prompt: Text("192.168.0.5:37123")).autocorrectionDisabled()
                    TextField("Pairing code", text: $code, prompt: Text("6 digits")).autocorrectionDisabled()
                    Button("Pair") { Task { if await store.pair(pairingAddress, code: code) { dismiss() } } }
                        .disabled(pairingAddress.isEmpty || code.isEmpty || store.isConnecting)
                    TextField("Address", text: $address, prompt: Text("192.168.0.5:5555")).autocorrectionDisabled()
                    Button("Connect") { Task { if await store.connect(address) { dismiss() } } }
                        .disabled(address.isEmpty || store.isConnecting)
                }
            } footer: {
                if showsAddresses {
                    Text("“Pair device with pairing code” shows the first address and the code. The address of a paired phone is under “IP address & Port”. A phone on a cable can switch by itself: choose Use Wi-Fi on its card in Devices.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: showsAddresses ? 640 : 430)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        .task { if await store.pairByCode() { dismiss() } }
        .onDisappear(perform: store.clearConnectionProblem)
    }

    private func step(_ symbol: String, _ text: String) -> some View {
        Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: symbol).foregroundStyle(.tint) }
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
