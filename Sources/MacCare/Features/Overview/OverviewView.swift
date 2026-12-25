// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct OverviewView: View {
    @Environment(MonitorStore.self) private var monitor
    @Environment(AppRouter.self) private var router

    var body: some View {
        GeometryReader { window in
            ScrollView {
                if let snapshot = monitor.snapshot {
                    content(snapshot, in: window.size)
                        .frame(maxWidth: 1100)
                        .padding(Spacing.large)
                        .frame(maxWidth: .infinity)
                } else {
                    ProgressView().containerRelativeFrame([.horizontal, .vertical])
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .navigationTitle(AppSection.overview.title)
    }

    private func content(_ snapshot: SystemSnapshot, in window: CGSize) -> some View {
        let isNarrow = window.width < 560
        let charts = isNarrow ? AnyLayout(VStackLayout(spacing: Spacing.medium)) : AnyLayout(HStackLayout(spacing: Spacing.medium))
        // The charts take the height the other rows leave free.
        let chartHeight = isNarrow ? 190 : min(max(window.height - 364, 190), 360)

        return VStack(spacing: Spacing.medium) {
            SummaryBanner(summary: snapshot.summary, onOpen: router.open)
            charts {
                UsageChart(
                    title: "CPU", symbol: "cpu", current: Format.percent(snapshot.cpuUsage), note: snapshot.cpuNote,
                    status: snapshot.cpuStatus, points: monitor.history, value: \.cpu
                )
                UsageChart(
                    title: "Memory", symbol: "memorychip", current: Format.memory(snapshot.memory.used),
                    detail: "of \(Format.memory(snapshot.memory.total))", note: snapshot.memory.note,
                    status: snapshot.memory.status, points: monitor.history, value: \.memory
                )
            }
            .frame(height: isNarrow ? 2 * chartHeight + Spacing.medium : chartHeight)
            HStack(spacing: Spacing.medium) { tiles(snapshot) }.frame(height: 132)
            Card {
                // One evenly spread row, or several when it does not fit.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.medium) { details(snapshot) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130))], spacing: Spacing.medium) { details(snapshot) }
                }
            }
        }
    }

    @ViewBuilder
    private func tiles(_ snapshot: SystemSnapshot) -> some View {
        MetricCard(
            title: "Storage", symbol: "internaldrive", value: "\(Format.disk(snapshot.disk.available)) free",
            fraction: snapshot.disk.fraction, note: "\(Format.percent(snapshot.disk.fraction)) full",
            status: snapshot.disk.status
        )
        MetricCard(
            title: "Heat", symbol: snapshot.thermal.symbol, value: snapshot.thermal.title,
            note: snapshot.thermal.note, status: snapshot.thermal.status
        )
        if let battery = snapshot.battery {
            MetricCard(
                title: "Battery", symbol: battery.symbol, value: Format.percent(battery.fraction),
                fraction: battery.fraction, note: battery.note, status: battery.status
            )
        }
    }

    @ViewBuilder
    private func details(_ snapshot: SystemSnapshot) -> some View {
        detail("Awake for", Format.duration(snapshot.uptime))
        detail("Swap used", Format.memory(snapshot.memory.swapUsed))
        detail("Compressed memory", Format.memory(snapshot.memory.compressed))
        if let temperature = snapshot.battery?.temperatureCelsius {
            detail("Battery temperature", "\(temperature.formatted(.number.precision(.fractionLength(0)))) °C")
        }
        if let cycles = snapshot.battery?.cycleCount { detail("Battery cycles", cycles.formatted()) }
    }

    private func detail(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.medium)).monospacedDigit()
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// How the Mac is doing in one sentence, with the place to fix the biggest problem.
private struct SummaryBanner: View {
    let summary: SystemSummary
    let onOpen: (AppDestination) -> Void

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: summary.status.symbol)
                .font(.title)
                .foregroundStyle(summary.status.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.title).font(.title3.weight(.semibold))
                Text(summary.message).font(.callout).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let destination = summary.destination {
                Button("Open \(destination.title)") { onOpen(destination) }
            }
        }
        .padding(Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(summary.status.color.opacity(0.1), in: .rect(cornerRadius: 10))
    }
}
