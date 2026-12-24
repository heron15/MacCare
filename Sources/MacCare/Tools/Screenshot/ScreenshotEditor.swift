// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import Observation

enum DrawingTool: String, CaseIterable, Identifiable {
    case pen, marker, line, arrow, rectangle, ellipse, text, pixelate

    var id: Self { self }

    var title: String {
        switch self {
        case .pen: "Pen"
        case .marker: "Marker"
        case .line: "Line"
        case .arrow: "Arrow"
        case .rectangle: "Rectangle"
        case .ellipse: "Ellipse"
        case .text: "Text"
        case .pixelate: "Hide details"
        }
    }

    var symbol: String {
        switch self {
        case .pen: "pencil.tip"
        case .marker: "highlighter"
        case .line: "line.diagonal"
        case .arrow: "arrow.up.right"
        case .rectangle: "rectangle"
        case .ellipse: "circle"
        case .text: "textformat"
        case .pixelate: "squareshape.split.3x3"
        }
    }
}

/// State shared by the drawing area and its toolbar.
@MainActor
@Observable
final class ScreenshotEditor {
    static let colors = [
        ColorValue(red: UInt8(255), green: 59, blue: 48), ColorValue(red: UInt8(255), green: 204, blue: 0),
        ColorValue(red: UInt8(52), green: 199, blue: 89), ColorValue(red: UInt8(0), green: 122, blue: 255),
        ColorValue(red: UInt8(0), green: 0, blue: 0), ColorValue(red: UInt8(255), green: 255, blue: 255),
    ]
    static let lineWidths: [Double] = [2, 4, 8]

    /// Nil means the mouse moves the selection instead of drawing.
    var tool: DrawingTool?
    var color = colors[0]
    var lineWidth = 4.0
    var document = AnnotationDocument() { didSet { onChange() } }

    @ObservationIgnored var onChange: () -> Void = {}
}
