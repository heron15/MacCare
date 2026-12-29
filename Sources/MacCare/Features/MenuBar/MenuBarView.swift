// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

struct MenuBarLabel: View {
    let monitor: MonitorStore
    let recorder: RecorderStore

    var body: some View {
        if recorder.isActive {
            Image(systemName: recorder.phase == .paused ? "pause.circle" : "record.circle.fill")
            Text(Format.clock(recorder.elapsed))
        } else {
            let isHot = (monitor.snapshot?.thermal ?? .normal) >= .hot
            if isHot { Image(systemName: "thermometer.high") } else { Image(nsImage: .menuBarLogo) }
            if let snapshot = monitor.snapshot { Text(Format.percent(snapshot.cpuUsage)) }
        }
    }
}

struct MenuBarView: View {
    @Environment(MonitorStore.self) private var monitor
    @Environment(ToolsStore.self) private var tools
    @Environment(AwakeStore.self) private var awake
    @Environment(TunnelStore.self) private var tunnels
    @Environment(UpdateStore.self) private var updates
    @Environment(AppRouter.self) private var router
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(spacing: Spacing.small) {
                LogoView()
                Text("MacCare").font(.headline)
            }
            ToolMenu(onStart: start)
            Divider()
            if let snapshot = monitor.snapshot {
                meter("CPU", Format.percent(snapshot.cpuUsage), snapshot.cpuUsage, snapshot.cpuStatus)
                meter("Memory", Format.memory(snapshot.memory.used), snapshot.memory.fraction, snapshot.memory.status)
                meter("Storage", "\(Format.disk(snapshot.disk.available)) free", snapshot.disk.fraction, snapshot.disk.status)
                HStack {
                    Text("Heat")
                    Spacer()
                    StatusLabel(text: snapshot.thermal.title, status: snapshot.thermal.status)
                }
            }
            MenuBarPorts { show(.ports) }
            MenuBarDevices { show(.devices) }
            if awake.isActive {
                Divider()
                HStack {
                    Label { AwakeTime() } icon: { Image(systemName: "cup.and.saucer.fill") }.help("Your Mac stays awake")
                    Spacer()
                    Button("Let It Sleep", action: awake.stop).controlSize(.small)
                }
            }
            if let release = updates.available {
                Divider()
                HStack {
                    Label("Version \(release.version.description) is available", systemImage: "arrow.down.circle")
                    Spacer()
                    Button("Show") {
                        router.open(.section(.about))
                        openMainWindow()
                    }
                    .controlSize(.small)
                }
            }
            if tunnels.count > 0 {
                Divider()
                HStack {
                    Label("^[\(tunnels.count) port](inflect: true) shared on the internet", systemImage: "globe").help("Anyone with the link can open it")
                    Spacer()
                    Button("Stop", action: tunnels.stopAll).controlSize(.small)
                }
            }
            Divider()
            HStack {
                Button("Open MacCare", action: openMainWindow)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .font(.callout)
        .padding(Spacing.medium)
        .frame(width: 280)
        .onAppear { monitor.viewerAppeared() }
        .onDisappear { monitor.viewerDisappeared() }
    }

    private func meter(_ title: String, _ value: String, _ fraction: Double, _ status: Status) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                if status != .good { Image(systemName: status.symbol).foregroundStyle(status.color) }
                Text(value).monospacedDigit().foregroundStyle(.secondary)
            }
            ProgressView(value: min(max(fraction, 0), 1)).tint(status == .good ? .accentColor : status.color)
        }
        .accessibilityElement(children: .combine)
    }

    private func start(_ action: ToolAction) {
        dismiss()
        Task {
            // The menu fades out. Starting right away would capture it.
            try? await Task.sleep(for: .milliseconds(250))
            // Some macOS versions ignore `dismiss` in menu bar windows.
            NSApp.windows.filter { $0.isVisible && $0.className.contains("MenuBarExtra") }.forEach { $0.orderOut(nil) }
            tools.perform(action)
        }
    }

    private func show(_ tool: DevToolID) {
        router.open(.devTool(tool))
        openMainWindow()
    }

    private func openMainWindow() {
        openWindow(id: WindowID.main)
        NSApp.activate()
    }
}
