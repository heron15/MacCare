// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

/// Standard container for a block of related content.
struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) { content }
            .padding(Spacing.medium)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.background.secondary, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.separator.opacity(0.6)) }
    }
}

struct StatusLabel: View {
    let text: String
    let status: Status

    var body: some View {
        Label {
            Text(text).foregroundStyle(.secondary)
        } icon: {
            Image(systemName: status.symbol).foregroundStyle(status.color)
        }
        .font(.caption)
        .lineLimit(1)
    }
}

/// One headline number with optional meter and a short note.
struct MetricCard: View {
    let title: String
    let symbol: String
    let value: String
    var fraction: Double?
    let note: String
    let status: Status

    var body: some View {
        Card {
            Label(title, systemImage: symbol)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let fraction {
                ProgressView(value: min(max(fraction, 0), 1))
                    .tint(status == .good ? .accentColor : status.color)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            StatusLabel(text: note, status: status)
        }
        .accessibilityElement(children: .combine)
    }
}

struct Tag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.quaternary, in: .capsule)
            .fixedSize()
    }
}

extension View {
    /// Bar with a summary and the main action, fixed to the bottom of a list.
    func bottomBar(@ViewBuilder content: () -> some View) -> some View {
        let bar = HStack(spacing: Spacing.medium, content: content)
            .font(.callout)
            .monospacedDigit()
            .padding(Spacing.medium)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
        return safeAreaInset(edge: .bottom, spacing: 0) { bar }
    }
}

/// White symbol on a coloured tile. Every symbol gets the same space, whatever its own shape is.
struct IconTile: View {
    let symbol: String
    let tint: Color
    let size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .resizable()
            .symbolVariant(.fill)
            .fontWeight(.medium)
            .scaledToFit()
            .foregroundStyle(.white)
            .frame(width: size * 0.6, height: size * 0.6)
            .frame(width: size, height: size)
            .background(tint.gradient, in: .rect(cornerRadius: size * 0.26))
            .accessibilityHidden(true)
    }
}

/// Puts views next to each other and goes on in a new line when there is no more room.
struct WrappingRow: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(in: proposal.width ?? .infinity, subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .unspecified)
        }
    }

    private func frames(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        var origin = CGPoint.zero
        var lineHeight: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(.unspecified)
            // The extra half point keeps rounding from starting a line too early.
            if origin.x > 0, origin.x + size.width > width + 0.5 {
                origin = CGPoint(x: 0, y: origin.y + lineHeight + spacing)
                lineHeight = 0
            }
            defer { origin.x += size.width + spacing }
            lineHeight = max(lineHeight, size.height)
            return CGRect(origin: origin, size: size)
        }
    }
}
