// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics

/// One drawing on a screenshot. Coordinates are points with the origin at the top left of the screen.
public struct Annotation: Sendable, Equatable {
    public enum Shape: Sendable, Equatable {
        case pen([CGPoint])
        case marker([CGPoint])
        case line(from: CGPoint, to: CGPoint)
        case arrow(from: CGPoint, to: CGPoint)
        case rectangle(CGRect)
        case ellipse(CGRect)
        case text(String, at: CGPoint)
        /// Hides what is underneath with large blocks.
        case pixelate(CGRect)
    }

    public var shape: Shape
    public var color: ColorValue
    public var lineWidth: CGFloat

    public init(shape: Shape, color: ColorValue, lineWidth: CGFloat) {
        self.shape = shape
        self.color = color
        self.lineWidth = lineWidth
    }

    public static func fontSize(forLineWidth lineWidth: CGFloat) -> CGFloat { 10 + lineWidth * 3 }
}

/// The drawings on one screenshot, with undo and redo.
public struct AnnotationDocument: Sendable, Equatable {
    public private(set) var annotations: [Annotation] = []
    private var undone: [Annotation] = []

    public init() {}

    public var canUndo: Bool { !annotations.isEmpty }
    public var canRedo: Bool { !undone.isEmpty }

    public mutating func add(_ annotation: Annotation) {
        annotations.append(annotation)
        undone = []
    }

    public mutating func undo() {
        if let last = annotations.popLast() { undone.append(last) }
    }

    public mutating func redo() {
        if let next = undone.popLast() { annotations.append(next) }
    }
}
