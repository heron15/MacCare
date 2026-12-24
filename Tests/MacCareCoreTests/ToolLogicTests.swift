// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import Testing
@testable import MacCareCore

struct ShortcutTests {
    @Test func displaysInMenuOrder() {
        let shortcut = Shortcut(keyCode: 1, modifiers: [.command, .shift, .control, .option], keyLabel: "S")
        #expect(shortcut.displayText == "⌃⌥⇧⌘S")
    }

    @Test func plainLettersAreNotAllowed() {
        #expect(!Shortcut(keyCode: 1, modifiers: [], keyLabel: "S").isAllowed)
        #expect(!Shortcut(keyCode: 1, modifiers: [.shift], keyLabel: "S").isAllowed)
        #expect(Shortcut(keyCode: 1, modifiers: [.option], keyLabel: "S").isAllowed)
        #expect(Shortcut(keyCode: 122, modifiers: [], keyLabel: "F1").isAllowed)
    }

    @Test func keyLabelDoesNotAffectEquality() {
        #expect(Shortcut(keyCode: 1, modifiers: [.option], keyLabel: "S") == Shortcut(keyCode: 1, modifiers: [.option], keyLabel: "স"))
    }
}

struct ColorValueTests {
    private func text(_ color: ColorValue, _ format: String) -> String? { color.formats.first { $0.name == format }?.text }

    @Test func formats() {
        let color = ColorValue(red: UInt8(51), green: 102, blue: 204)
        #expect(color.hex == "#3366CC")
        #expect(text(color, "RGB") == "rgb(51, 102, 204)")
        #expect(text(color, "HSL") == "hsl(220, 60%, 50%)")
        #expect(text(color, "HSB") == "220°, 75%, 80%")
        #expect(text(color, "Flutter") == "Color(0xFF3366CC)")
        #expect(text(color, "SwiftUI") == "Color(red: 0.200, green: 0.400, blue: 0.800)")
    }

    @Test(arguments: [
        (ColorValue(red: UInt8(0), green: 0, blue: 0), "hsl(0, 0%, 0%)"),
        (ColorValue(red: UInt8(255), green: 255, blue: 255), "hsl(0, 0%, 100%)"),
        (ColorValue(red: UInt8(255), green: 0, blue: 128), "hsl(330, 100%, 50%)"),
    ])
    func extremes(color: ColorValue, expected: String) {
        #expect(text(color, "HSL") == expected)
    }

    @Test func wideGamutIsClamped() {
        #expect(ColorValue(red: 1.2, green: -0.1, blue: 0.5).hex == "#FF0080")
    }
}

struct FileTransferTests {
    private let home: TemporaryHome
    init() throws { home = try TemporaryHome() }

    private func url(_ path: String) -> URL { URL(fileURLWithPath: home.path + "/" + path) }

    @Test func movesAndCopiesWithoutOverwriting() async throws {
        try home.file("from/a.txt", bytes: 5)
        try home.file("to/a.txt", bytes: 1)
        let copied = await FileTransfer.transfer([url("from/a.txt")], to: url("to"), mode: .copy)
        #expect(copied.completed.count == 1 && home.exists("from/a.txt") && home.exists("to/a 2.txt"))
        let moved = await FileTransfer.transfer([url("from/a.txt")], to: url("to"), mode: .move)
        #expect(moved.failures.isEmpty && !home.exists("from/a.txt") && home.exists("to/a 3.txt"))
        #expect(try Data(contentsOf: url("to/a.txt")).count == 1)
    }

    @Test func movingIntoTheSameFolderChangesNothing() async throws {
        try home.file("from/a.txt")
        _ = await FileTransfer.transfer([url("from/a.txt")], to: url("from"), mode: .move)
        #expect(home.exists("from/a.txt") && !home.exists("from/a 2.txt"))
    }

    @Test func missingFileIsReported() async throws {
        try home.folder("to")
        try home.file("from/b.txt")
        let result = await FileTransfer.transfer([url("gone"), url("from/b.txt")], to: url("to"), mode: .move)
        #expect(result.failures.count == 1 && home.exists("to/b.txt"))
    }
}

struct SelectionModelTests {
    @Test func resizingKeepsTheOppositeEdge() {
        let rect = CGRect(x: 100, y: 100, width: 300, height: 200)
        let minimum = CGSize(width: 80, height: 60)
        let offset = CGSize(width: 40, height: 30)
        #expect(SelectionModel.Handle.bottomRight.resize(rect, by: offset, minimumSize: minimum) == CGRect(x: 100, y: 100, width: 340, height: 230))
        #expect(SelectionModel.Handle.topLeft.resize(rect, by: offset, minimumSize: minimum) == CGRect(x: 140, y: 130, width: 260, height: 170))
        #expect(SelectionModel.Handle.right.resize(rect, by: offset, minimumSize: minimum) == CGRect(x: 100, y: 100, width: 340, height: 200))
        let tooSmall = CGSize(width: 1000, height: 1000)
        #expect(SelectionModel.Handle.topLeft.resize(rect, by: tooSmall, minimumSize: minimum) == CGRect(x: 320, y: 240, width: 80, height: 60))
    }

    private func drag(_ model: inout SelectionModel, _ from: CGPoint, _ to: CGPoint) {
        model.beginDrag(at: from)
        model.drag(to: to)
        model.endDrag()
    }

    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)

    @Test func drawsInAnyDirectionAndStaysOnScreen() {
        var model = SelectionModel(bounds: screen)
        drag(&model, CGPoint(x: 300, y: 300), CGPoint(x: 100, y: 200))
        #expect(model.rect == CGRect(x: 100, y: 200, width: 200, height: 100))
        drag(&model, CGPoint(x: 900, y: 700), CGPoint(x: 5000, y: 5000))
        #expect(model.rect == CGRect(x: 900, y: 700, width: 100, height: 100))
    }

    @Test func movesWithoutLeavingTheScreen() {
        var model = SelectionModel(bounds: screen, rect: CGRect(x: 100, y: 100, width: 200, height: 200))
        drag(&model, CGPoint(x: 200, y: 200), CGPoint(x: 250, y: 220))
        #expect(model.rect == CGRect(x: 150, y: 120, width: 200, height: 200))
        drag(&model, CGPoint(x: 250, y: 220), CGPoint(x: 0, y: 0))
        #expect(model.rect == CGRect(x: 0, y: 0, width: 200, height: 200))
    }

    @Test func resizesFromEdgesAndCorners() {
        var model = SelectionModel(bounds: screen, rect: CGRect(x: 100, y: 100, width: 200, height: 200))
        drag(&model, CGPoint(x: 300, y: 300), CGPoint(x: 400, y: 350))
        #expect(model.rect == CGRect(x: 100, y: 100, width: 300, height: 250))
        drag(&model, CGPoint(x: 100, y: 225), CGPoint(x: 50, y: 0))
        #expect(model.rect == CGRect(x: 50, y: 100, width: 350, height: 250))
        drag(&model, CGPoint(x: 400, y: 225), CGPoint(x: 10, y: 225))
        #expect(model.rect == CGRect(x: 10, y: 100, width: 40, height: 250))
    }

    @Test func clickClearsSelection() {
        var model = SelectionModel(bounds: screen, rect: CGRect(x: 100, y: 100, width: 200, height: 200))
        drag(&model, CGPoint(x: 700, y: 700), CGPoint(x: 702, y: 701))
        #expect(model.rect == nil)
    }
}

struct AnnotationTests {
    private let red = ColorValue(red: UInt8(255), green: 0, blue: 0)

    @Test func undoAndRedo() {
        var document = AnnotationDocument()
        let first = Annotation(shape: .rectangle(.zero), color: red, lineWidth: 1)
        let second = Annotation(shape: .ellipse(.zero), color: red, lineWidth: 1)
        document.add(first)
        document.add(second)
        document.undo()
        #expect(document.annotations == [first] && document.canRedo)
        document.redo()
        #expect(document.annotations == [first, second])
        document.undo()
        document.add(first)
        #expect(!document.canRedo)
    }

    /// A Retina screen of 100 x 100 points: top half white, bottom half black.
    private func screenImage() -> CGImage {
        let context = CGContext(
            data: nil, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 100, width: 200, height: 100))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 200, height: 100))
        return context.makeImage()!
    }

    /// `x` and `y` in pixels from the top left.
    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [UInt8] {
        let data = image.dataProvider!.data! as Data
        let start = y * image.bytesPerRow + x * image.bitsPerPixel / 8
        return Array(data[start..<start + 3])
    }

    @Test func exportCropsAtFullResolutionAndDrawsInPlace() throws {
        let screen = CGRect(x: 0, y: 0, width: 100, height: 100)
        let arrow = Annotation(shape: .line(from: CGPoint(x: 20, y: 40), to: CGPoint(x: 60, y: 40)), color: red, lineWidth: 4)
        let image = try #require(AnnotationRenderer.export(
            image: screenImage(), screen: screen, selection: CGRect(x: 10, y: 30, width: 60, height: 40), annotations: [arrow], pixelated: nil
        ))
        #expect(image.width == 120 && image.height == 80)
        #expect(pixel(image, 5, 5) == [255, 255, 255])
        #expect(pixel(image, 5, 75) == [0, 0, 0])
        #expect(pixel(image, 60, 20) == [255, 0, 0])
    }

    @Test func pixelateHidesDetailOnlyInsideItsArea() throws {
        let screen = CGRect(x: 0, y: 0, width: 100, height: 100)
        let source = screenImage()
        let blocks = try #require(AnnotationRenderer.pixelate(source, blockSize: 60))
        let hidden = Annotation(shape: .pixelate(CGRect(x: 0, y: 40, width: 50, height: 20)), color: red, lineWidth: 1)
        let image = try #require(AnnotationRenderer.export(
            image: source, screen: screen, selection: screen, annotations: [hidden], pixelated: blocks
        ))
        #expect(pixel(image, 20, 98) == pixel(image, 20, 102), "the edge must be gone inside the area")
        #expect(pixel(image, 180, 98) == [255, 255, 255] && pixel(image, 180, 102) == [0, 0, 0])
    }

    @Test func pngKeepsRetinaScale() throws {
        let data = try #require(ImageCoding.png(from: screenImage(), scale: 2))
        let thumbnail = try #require(ImageCoding.thumbnail(fromImageData: data, maximumPixels: 50))
        #expect(thumbnail.count < data.count * 2)
        #expect(ImageCoding.png(fromImageData: data) != nil)
        #expect(ImageCoding.png(fromImageData: Data([1, 2, 3])) == nil)
    }
}
