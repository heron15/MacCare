// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Charts
import SwiftUI

/// Current usage with the last five minutes below it. Hovering shows the exact value.
struct UsageChart: View {
    let title: String
    let symbol: String
    let current: String
    var detail: String?
    let note: String
    let status: Status
    let points: [UsagePoint]
    let value: KeyPath<UsagePoint, Double>

    @State private var hoveredDate: Date?

    var body: some View {
        Card {
            HStack {
                Label(title, systemImage: symbol).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                StatusLabel(text: note, status: status)
            }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Text(current).font(.title.weight(.semibold))
                if let detail { Text(detail).font(.callout).foregroundStyle(.secondary) }
                Spacer(minLength: Spacing.small)
                Text(caption).font(.caption).foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .lineLimit(1)
            if points.count < 2 {
                Text("Collecting data…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                chart
            }
        }
    }

    private var hovered: UsagePoint? {
        guard let hoveredDate else { return nil }
        return points.min { abs($0.date.timeIntervalSince(hoveredDate)) < abs($1.date.timeIntervalSince(hoveredDate)) }
    }

    private var caption: String {
        guard let hovered else { return "Last 5 minutes" }
        return "\(Format.percent(hovered[keyPath: value])) at \(hovered.date.formatted(date: .omitted, time: .standard))"
    }

    private var chart: some View {
        Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Time", point.date), y: .value(title, point[keyPath: value]))
                    .foregroundStyle(Color.accentColor.opacity(0.12))
                LineMark(x: .value("Time", point.date), y: .value(title, point[keyPath: value]))
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let hovered {
                RuleMark(x: .value("Time", hovered.date))
                    .foregroundStyle(.secondary.opacity(0.5))
                PointMark(x: .value("Time", hovered.date), y: .value(title, hovered[keyPath: value]))
                    .foregroundStyle(Color.accentColor)
                    .symbolSize(64)
            }
        }
        .chartYScale(domain: 0...1)
        .chartYAxis {
            AxisMarks(values: [0, 0.5, 1]) { mark in
                AxisGridLine().foregroundStyle(.separator.opacity(0.5))
                AxisValueLabel { if let fraction = mark.as(Double.self) { Text(Format.percent(fraction)) } }
            }
        }
        .chartXAxis(.hidden)
        .chartXSelection(value: $hoveredDate)
        .accessibilityLabel("\(title) over the last five minutes")
    }
}
