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
    @Environment(AppRouter.self) private var router
    @Environment(ToolsStore.self) private var tools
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
            Divider()
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Using the most CPU").font(.caption).foregroundStyle(.secondary)
                ForEach(monitor.topGroups.prefix(4)) { group in
                    Button { openMainWindow { router.showProcess(group.id) } } label: { row(group) }
                        .buttonStyle(.plain)
                }
            }
            Divider()
            HStack {
                Button("Open MacCare") { openMainWindow {} }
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

    private func row(_ group: ProcessGroup) -> some View {
        HStack(spacing: Spacing.small) {
            ProcessIcon(group: group, size: 16)
            Text(group.name).lineLimit(1)
            Spacer()
            Text(Format.cpu(group.cpuPercent)).monospacedDigit().foregroundStyle(.secondary)
        }
        .contentShape(.rect)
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

    private func openMainWindow(_ prepare: () -> Void) {
        prepare()
        openWindow(id: WindowID.main)
        NSApp.activate()
    }
}
