// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct ColorResultView: View {
    let color: ColorValue
    let onPickAgain: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: "Color", onClose: onClose)
            Divider()
            VStack(alignment: .leading, spacing: Spacing.medium) {
                HStack(spacing: Spacing.medium) {
                    ColorSwatch(color: color, size: 44)
                    Text(color.hex).font(.title2.weight(.semibold)).textSelection(.enabled)
                    Spacer()
                    Button("Pick Again", systemImage: "eyedropper", action: onPickAgain)
                }
                ColorFormatList(color: color)
            }
            .padding(Spacing.medium)
        }
        .frame(width: 320)
        .panelBackground()
    }
}

/// All codes of a color, each with a copy button.
struct ColorFormatList: View {
    let color: ColorValue
    @State private var copied: String?

    var body: some View {
        VStack(spacing: Spacing.small) {
            ForEach(color.formats) { format in
                HStack {
                    Text(format.name).foregroundStyle(.secondary).frame(width: 60, alignment: .leading)
                    Text(format.text).monospaced().lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(copied == format.name ? "Copied" : "Copy", systemImage: copied == format.name ? "checkmark" : "doc.on.doc") {
                        ColorPickerStore.copy(format.text)
                        copied = format.name
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Copy \(format.name)")
                }
                .font(.callout)
            }
        }
    }
}

struct ColorSwatch: View {
    let color: ColorValue
    var size: CGFloat = 28

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.22)
            .fill(Color(nsColor: NSColor(color)))
            .overlay { RoundedRectangle(cornerRadius: size * 0.22).strokeBorder(.separator) }
            .frame(width: size, height: size)
            .accessibilityLabel(color.hex)
    }
}
