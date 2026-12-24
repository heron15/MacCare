// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import Charts
import MacCareCore
import SwiftUI

/// Details below the menu bar item: speed, the last minute, today's total and the busiest apps.
struct NetworkSpeedView: View {
    @Environment(NetworkSpeedStore.self) private var network

    var body: some View {
        @Bindable var network = network
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack {
                Text("Network Speed").font(.headline)
                Spacer()
                NetworkUnitPicker(unit: $network.unit).labelsHidden().controlSize(.small).fixedSize()
            }
            NetworkSpeedSummary()
            NetworkSpeedChart(points: network.history, unit: network.unit).frame(height: 90)
            Divider()
            HStack {
                Text("Today").foregroundStyle(.secondary)
                Spacer()
                NetworkTotals(total: network.today)
            }
            Divider()
            Text("Using the network now").font(.caption).foregroundStyle(.secondary)
            apps
        }
        .font(.callout)
        .padding(Spacing.medium)
        .frame(width: 330)
    }

    /// Always the same height, so the window does not jump with every update.
    private var apps: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            if let apps = network.apps {
                if apps.isEmpty { Text("No app is using it.").foregroundStyle(.secondary) }
                ForEach(apps.prefix(5)) { NetworkAppRow(app: $0, unit: network.unit) }
            } else {
                HStack(spacing: Spacing.small) {
                    ProgressView().controlSize(.small)
                    Text("Measuring…").foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
    }
}

enum NetworkColors {
    static let download = adaptive(light: 0x257DE0, dark: 0x338CED)
    static let upload = adaptive(light: 0xF47230, dark: 0xE76624)

    private static func adaptive(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1
            )
        })
    }
}

/// Both speeds in large numbers. The colored arrows also explain the lines of the chart.
struct NetworkSpeedSummary: View {
    @Environment(NetworkSpeedStore.self) private var network

    var body: some View {
        HStack(spacing: Spacing.medium) {
            speed("Download", "arrow.down.circle.fill", NetworkColors.download, network.rate.download)
            speed("Upload", "arrow.up.circle.fill", NetworkColors.upload, network.rate.upload)
        }
    }

    private func speed(_ title: String, _ symbol: String, _ color: Color, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: symbol).foregroundStyle(color)
                Text(title).foregroundStyle(.secondary)
            }
            .font(.caption)
            Text(network.unit.text(value)).font(.title2.weight(.semibold)).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct NetworkTotals: View {
    let total: NetworkCounters

    var body: some View {
        Text("↓ \(Format.disk(Int64(clamping: total.received)))   ↑ \(Format.disk(Int64(clamping: total.sent)))").monospacedDigit()
    }
}

struct NetworkUnitPicker: View {
    @Binding var unit: NetworkUnit

    var body: some View {
        Picker("Unit", selection: $unit) {
            Text("MB/s").tag(NetworkUnit.bytes)
            Text("Mbps").tag(NetworkUnit.bits)
        }
        .pickerStyle(.segmented)
    }
}

/// The last minute of both directions on one scale. Hovering shows the exact values.
private struct NetworkSpeedChart: View {
    let points: [NetworkSpeedPoint]
    let unit: NetworkUnit
    @State private var hoveredDate: Date?

    var body: some View {
        Chart {
            ForEach(points) { point in
                line(point, "Download", point.rate.download, NetworkColors.download)
                line(point, "Upload", point.rate.upload, NetworkColors.upload)
            }
            if let hovered {
                RuleMark(x: .value("Time", hovered.date))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        Text("↓ \(unit.text(hovered.rate.download))  ↑ \(unit.text(hovered.rate.upload))")
                            .font(.caption)
                            .monospacedDigit()
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.background, in: .rect(cornerRadius: 5))
                    }
            }
        }
        .chartXScale(domain: end.addingTimeInterval(-Double(NetworkSpeedStore.historyLength))...end)
        .chartYScale(domain: 0...top)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(values: [0, top / 2, top]) { mark in
                AxisGridLine().foregroundStyle(.separator.opacity(0.5))
                AxisValueLabel { if let value = mark.as(Double.self) { Text(unit.text(value)).font(.caption2) } }
            }
        }
        .chartXSelection(value: $hoveredDate)
        .accessibilityLabel("Network speed over the last minute")
    }

    private var end: Date { points.last?.date ?? .now }

    /// A quiet network must not look busy, so the scale never gets smaller than 100 KB/s.
    private var top: Double { max(points.map { max($0.rate.download, $0.rate.upload) }.max() ?? 0, 100_000) * 1.05 }

    private var hovered: NetworkSpeedPoint? {
        guard let hoveredDate else { return nil }
        return points.min { abs($0.date.timeIntervalSince(hoveredDate)) < abs($1.date.timeIntervalSince(hoveredDate)) }
    }

    private func line(_ point: NetworkSpeedPoint, _ name: String, _ value: Double, _ color: Color) -> some ChartContent {
        LineMark(x: .value("Time", point.date), y: .value("Speed", value), series: .value("Direction", name))
            .foregroundStyle(color)
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }
}

private struct NetworkAppRow: View {
    let app: NetworkAppUsage
    let unit: NetworkUnit

    var body: some View {
        HStack(spacing: Spacing.small) {
            icon.frame(width: 16, height: 16)
            Text(app.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: Spacing.small)
            Text("↓ \(unit.text(app.rate.download))").frame(width: 72, alignment: .trailing)
            Text("↑ \(unit.text(app.rate.upload))").frame(width: 72, alignment: .trailing)
        }
        .font(.caption)
        .monospacedDigit()
        .help(app.id)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var icon: some View {
        if app.id.hasSuffix(".app") {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.id)).resizable()
        } else {
            Image(systemName: "gearshape").foregroundStyle(.secondary)
        }
    }
}
