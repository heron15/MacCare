// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics

/// A rectangle the user draws, moves and resizes. Coordinates start at the top left.
public struct SelectionModel: Sendable, Equatable {
    public enum Handle: Sendable, CaseIterable {
        case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

        /// Position within the rectangle, 0...1 on each axis.
        var anchor: CGPoint {
            switch self {
            case .topLeft: CGPoint(x: 0, y: 0)
            case .top: CGPoint(x: 0.5, y: 0)
            case .topRight: CGPoint(x: 1, y: 0)
            case .right: CGPoint(x: 1, y: 0.5)
            case .bottomRight: CGPoint(x: 1, y: 1)
            case .bottom: CGPoint(x: 0.5, y: 1)
            case .bottomLeft: CGPoint(x: 0, y: 1)
            case .left: CGPoint(x: 0, y: 0.5)
            }
        }

        /// Moves the edges this handle holds. The opposite edges stay in place, also at the minimum size.
        public func resize(_ rect: CGRect, by offset: CGSize, minimumSize: CGSize) -> CGRect {
            var result = rect
            if anchor.x != 0.5 {
                result.size.width = max(minimumSize.width, rect.width + (anchor.x == 1 ? offset.width : -offset.width))
                if anchor.x == 0 { result.origin.x = rect.maxX - result.width }
            }
            if anchor.y != 0.5 {
                result.size.height = max(minimumSize.height, rect.height + (anchor.y == 1 ? offset.height : -offset.height))
                if anchor.y == 0 { result.origin.y = rect.maxY - result.height }
            }
            return result
        }
    }

    public enum Target: Sendable, Equatable {
        case handle(Handle), inside, outside
    }

    private struct Drag: Equatable {
        let target: Target
        let start: CGPoint
        let original: CGRect
    }

    public static let minimumSize: CGFloat = 8
    private static let handleReach: CGFloat = 9

    public let bounds: CGRect
    public private(set) var rect: CGRect?
    private var drag: Drag?

    public init(bounds: CGRect, rect: CGRect? = nil) {
        self.bounds = bounds
        self.rect = rect
    }

    public var isDragging: Bool { drag != nil }

    public func position(of handle: Handle) -> CGPoint? {
        rect.map { CGPoint(x: $0.minX + $0.width * handle.anchor.x, y: $0.minY + $0.height * handle.anchor.y) }
    }

    public func target(at point: CGPoint) -> Target {
        guard let rect else { return .outside }
        let handle = Handle.allCases.first { handle in
            guard let position = position(of: handle) else { return false }
            return abs(position.x - point.x) <= Self.handleReach && abs(position.y - point.y) <= Self.handleReach
        }
        if let handle { return .handle(handle) }
        return rect.contains(point) ? .inside : .outside
    }

    /// Dragging a handle resizes, dragging inside moves, dragging outside starts a new rectangle.
    public mutating func beginDrag(at point: CGPoint) {
        let target = target(at: point)
        drag = Drag(target: target, start: point, original: rect ?? CGRect(origin: point, size: .zero))
        if target == .outside { rect = nil }
    }

    public mutating func drag(to point: CGPoint) {
        guard let drag else { return }
        let point = CGPoint(x: min(max(point.x, bounds.minX), bounds.maxX), y: min(max(point.y, bounds.minY), bounds.maxY))
        switch drag.target {
        case .outside:
            rect = Self.rect(from: drag.start, to: point)
        case .inside:
            var moved = drag.original.offsetBy(dx: point.x - drag.start.x, dy: point.y - drag.start.y)
            moved.origin.x = min(max(moved.minX, bounds.minX), bounds.maxX - moved.width)
            moved.origin.y = min(max(moved.minY, bounds.minY), bounds.maxY - moved.height)
            rect = moved
        case let .handle(handle):
            // The opposite edge stays where it is. Crossing it flips the rectangle.
            let original = drag.original
            let anchor = handle.anchor
            let x = anchor.x == 0 ? (original.maxX, point.x) : anchor.x == 1 ? (original.minX, point.x) : (original.minX, original.maxX)
            let y = anchor.y == 0 ? (original.maxY, point.y) : anchor.y == 1 ? (original.minY, point.y) : (original.minY, original.maxY)
            rect = Self.rect(from: CGPoint(x: x.0, y: y.0), to: CGPoint(x: x.1, y: y.1))
        }
    }

    /// Rounds to whole points. A click without a real drag clears the selection.
    public mutating func endDrag() {
        drag = nil
        guard let current = rect?.integral.intersection(bounds),
              current.width >= Self.minimumSize, current.height >= Self.minimumSize else {
            rect = nil
            return
        }
        rect = current
    }

    public mutating func selectAll() {
        drag = nil
        rect = bounds
    }

    public mutating func clear() {
        drag = nil
        rect = nil
    }

    private static func rect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }
}
