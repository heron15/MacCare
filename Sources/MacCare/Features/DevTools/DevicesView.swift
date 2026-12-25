// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI
import UniformTypeIdentifiers

struct DevicesView: View {
    @Environment(DevicesStore.self) private var store
    @State private var isConnecting = false

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.large) {
                if !store.running.isEmpty {
                    section("Running") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: Spacing.medium, alignment: .top)], spacing: Spacing.medium) {
                            ForEach(store.running) { RunningDeviceCard(device: $0) }
                        }
                    }
                }
                if !store.stopped.isEmpty {
                    section("Not running") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: Spacing.medium)], spacing: Spacing.small) {
                            ForEach(store.stopped) { StoppedDeviceRow(device: $0) }
                        }
                    }
                }
                if store.hasLoaded { notes }
            }
            .frame(maxWidth: 1100, alignment: .leading)
            .padding(Spacing.large)
            .frame(maxWidth: .infinity)
        }
        .overlay {
            if !store.hasLoaded {
                ProgressView("Looking for devices…")
            } else if store.list.devices.isEmpty {
                ContentUnavailableView(
                    "No devices", systemImage: "iphone.slash",
                    description: Text("Create a simulator in Xcode or an emulator in Android Studio, or connect an Android phone with USB debugging on.")
                )
            }
        }
        .toolbar {
            if store.list.hasAndroidTools {
                Button("Connect over Wi-Fi…", systemImage: "wifi") { isConnecting = true }.help("Connect an Android device in the same Wi-Fi")
            }
        }
        .sheet(item: $store.logDevice) { DeviceLogView(device: $0) }
        .sheet(item: $store.filesDevice) { DeviceFilesView(device: $0) }
        .sheet(isPresented: $isConnecting) { NavigationStack { WirelessDeviceView() } }
        .task { await store.watch() }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(title).font(.headline)
            content()
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !store.list.hasXcode { Text("Install Xcode to see iOS simulators.") }
            if !store.list.hasAndroidTools { Text("Install Android Studio to see emulators and Android phones.") }
            Text("A connected iPhone is not listed. Use Xcode for it.")
            if store.list.hasAndroidTools, !store.service.canMirror { Text("Show Screen needs scrcpy. Install it in Terminal with: brew install scrcpy").textSelection(.enabled) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

private struct StoppedDeviceRow: View {
    let device: Device
    @Environment(DevicesStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(spacing: Spacing.medium) {
                DeviceTitle(device: device)
                Spacer(minLength: 0)
                if store.busy.contains(device.id) { ProgressView().controlSize(.small) } else {
                    Button("Start") { Task { await store.start(device) } }.controlSize(.small)
                }
            }
            if let problem = store.problems[device.id] { ProblemLabel(text: problem) }
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, 8)
        .background(.background.secondary, in: .rect(cornerRadius: 8))
    }
}

private struct DeviceTitle: View {
    let device: Device

    var body: some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: device.symbol).foregroundStyle(.secondary).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(device.name).lineLimit(1)
                Text(device.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A device that is on, with everything that can be done with it.
private struct RunningDeviceCard: View {
    let device: Device
    @Environment(DevicesStore.self) private var store
    @State private var link = ""
    @State private var isDropping = false
    @State private var isChoosingFile = false
    @State private var clearing: DeviceApp?

    private var fileExtension: String { device.isAndroid ? "apk" : "app" }

    var body: some View {
        Card {
            HStack {
                DeviceTitle(device: device)
                Spacer()
                if store.busy.contains(device.id) || device.state == .starting { ProgressView().controlSize(.small) }
                if device.canStartAndStop { Button("Stop") { Task { await store.stop(device) } }.controlSize(.small) }
            }
            switch device.state {
            case .ready: actions.disabled(store.busy.contains(device.id))
            case .starting: Text("Starting…").font(.callout).foregroundStyle(.secondary)
            case .unauthorized: Text("Unlock the phone and allow USB debugging for this Mac.").font(.callout).foregroundStyle(.secondary)
            case .off: EmptyView()
            }
            if let problem = store.problems[device.id] { ProblemLabel(text: problem) }
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(spacing: Spacing.small) {
                TextField("Link", text: $link, prompt: Text("Open a link, such as myapp://home"))
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .onSubmit(openLink)
                if !store.recentLinks.isEmpty {
                    Menu("Recent links", systemImage: "clock") {
                        ForEach(store.recentLinks, id: \.self) { recent in Button(recent) { link = recent; openLink() } }
                    }
                    .labelStyle(.iconOnly).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                }
                Button("Open", action: openLink).disabled(link.isEmpty)
            }
            HStack(spacing: Spacing.small) {
                Button("Screenshot", systemImage: "camera") { Task { await store.takeScreenshot(of: device) } }
                Menu("Appearance", systemImage: "circle.lefthalf.filled") {
                    Button("Light") { Task { await store.setAppearance(.light, on: device) } }
                    Button("Dark") { Task { await store.setAppearance(.dark, on: device) } }
                }
                .fixedSize()
                Menu("Clear Data", systemImage: "eraser") {
                    let apps = store.apps[device.id] ?? []
                    if apps.isEmpty { Text("No apps you installed") }
                    ForEach(apps) { app in Button(app.name) { clearing = app } }
                }
                .fixedSize()
            }
            .lineLimit(1)
            HStack(spacing: Spacing.small) {
                Button("Log", systemImage: "text.alignleft") { store.logDevice = device }
                if device.isAndroid {
                    Button("Files", systemImage: "folder") { store.filesDevice = device }
                    Button("Show Screen", systemImage: "rectangle.on.rectangle") { Task { await store.mirror(device) } }
                        .help("See and control the device in a window, with scrcpy")
                    if device.kind == .phone {
                        if device.isWireless {
                            Button("Disconnect", systemImage: "wifi.slash") { Task { await store.disconnect(device) } }
                        } else {
                            Button("Use Wi-Fi", systemImage: "wifi") { Task { await store.switchToWiFi(device) } }
                                .help("Connect over Wi-Fi, so the cable can be unplugged")
                        }
                    }
                } else {
                    Menu("App Folder", systemImage: "folder") {
                        let apps = store.apps[device.id] ?? []
                        if apps.isEmpty { Text("No apps you installed") }
                        ForEach(apps) { app in Button(app.name) { Task { await store.openDataFolder(of: app, on: device) } } }
                    }
                    .fixedSize()
                    .help("Open the files, databases and settings of an app in Finder")
                }
            }
            .lineLimit(1)
            installArea
        }
        .task(id: store.apps[device.id] == nil) { await store.loadApps(on: device) }
        .alert("Clear the data of \(clearing?.name ?? "")?", isPresented: Binding(get: { clearing != nil }, set: { if !$0 { clearing = nil } }), presenting: clearing) { app in
            Button("Clear Data", role: .destructive) { Task { await store.clearData(of: app, on: device) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Its files, settings and databases on \(device.name) are deleted. The app stays installed.")
        }
    }

    private var installArea: some View {
        Button { isChoosingFile = true } label: {
            Label("Drop an .\(fileExtension) here to install it", systemImage: "square.and.arrow.down")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(isDropping ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator, style: StrokeStyle(lineWidth: 1, dash: [5])) }
        .dropDestination(for: URL.self) { files, _ in
            Task { await store.install(files, on: device) }
            return true
        } isTargeted: { isDropping = $0 }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [device.isAndroid ? UTType(filenameExtension: "apk") ?? .data : .application]) { result in
            if case let .success(file) = result { Task { await store.install([file], on: device) } }
        }
    }

    private func openLink() {
        guard !link.isEmpty else { return }
        Task { await store.open(link, on: device) }
    }
}

private extension Device {
    var symbol: String {
        switch kind {
        case .simulator: name.contains("iPad") ? "ipad" : name.contains("Watch") ? "applewatch" : name.contains("TV") ? "appletv" : "iphone"
        case .emulator: "candybarphone"
        case .phone: "smartphone"
        }
    }
}
