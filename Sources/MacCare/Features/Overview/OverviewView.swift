import MacCareCore
import SwiftUI

struct OverviewView: View {
    @Environment(MonitorStore.self) private var monitor

    var body: some View {
        ScrollView {
            if let snapshot = monitor.snapshot {
                VStack(spacing: Spacing.medium) {
                    metrics(snapshot)
                    HStack(spacing: Spacing.medium) {
                        UsageChart(title: "CPU", points: monitor.history, value: \.cpu)
                        UsageChart(title: "Memory", points: monitor.history, value: \.memory)
                    }
                    .frame(height: 150)
                    TopProcessesCard(groups: monitor.topGroups)
                    details(snapshot)
                }
                .padding(Spacing.large)
            } else {
                ProgressView().containerRelativeFrame([.horizontal, .vertical])
            }
        }
        .navigationTitle(AppSection.overview.title)
    }

    private func metrics(_ snapshot: SystemSnapshot) -> some View {
        HStack(spacing: Spacing.medium) {
            MetricCard(
                title: "CPU", symbol: "cpu", value: Format.percent(snapshot.cpuUsage),
                fraction: snapshot.cpuUsage, note: snapshot.cpuNote, status: snapshot.cpuStatus
            )
            MetricCard(
                title: "Memory", symbol: "memorychip", value: Format.memory(snapshot.memory.used),
                fraction: snapshot.memory.fraction, note: snapshot.memory.note, status: snapshot.memory.status
            )
            MetricCard(
                title: "Storage", symbol: "internaldrive", value: "\(Format.disk(snapshot.disk.available)) free",
                fraction: snapshot.disk.fraction, note: "\(Format.percent(snapshot.disk.fraction)) full",
                status: snapshot.disk.status
            )
            MetricCard(
                title: "Heat", symbol: snapshot.thermal.symbol, value: snapshot.thermal.title,
                note: snapshot.thermal.note, status: snapshot.thermal.status
            )
        }
        .frame(height: 118)
    }

    private func details(_ snapshot: SystemSnapshot) -> some View {
        HStack(spacing: Spacing.large) {
            if let battery = snapshot.battery {
                detail("Battery", Format.percent(battery.fraction) + (battery.isCharging ? ", charging" : ""))
                if let temperature = battery.temperatureCelsius {
                    detail("Battery temperature", "\(temperature.formatted(.number.precision(.fractionLength(0)))) °C")
                }
                if let cycles = battery.cycleCount { detail("Battery cycles", cycles.formatted()) }
            }
            detail("Swap", Format.memory(snapshot.memory.swapUsed))
            detail("Awake for", Format.duration(snapshot.uptime))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.small)
    }

    private func detail(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
