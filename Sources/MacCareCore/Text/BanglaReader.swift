// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation

/// Reads Bangla with the bundled BanglaReader program (see `Helpers/BanglaReader`), because macOS cannot.
/// Pictures are handed over in memory and never written to disk.
public struct BanglaReader: Sendable {
    private let program: URL
    private let modelFolder: URL

    /// Nil if the app was built without the reader.
    public init?(program: URL, modelFolder: URL) {
        self.program = program
        self.modelFolder = modelFolder
        let model = modelFolder.appending(path: "ben.traineddata")
        guard FileManager.default.isExecutableFile(atPath: program.path), FileManager.default.fileExists(atPath: model.path) else { return nil }
    }

    /// The words of every line, in the order of `boxes`.
    func read(_ boxes: [CGRect], in image: CGImage) throws -> [[TextWord]] {
        var result = [[TextWord]](repeating: [], count: boxes.count)
        let pictures = boxes.enumerated().compactMap { index, box in LinePicture(image, box: box).map { (line: index, picture: $0) } }
        guard !pictures.isEmpty else { return result }

        let input = pictures.reduce(into: Data()) { $0 += $1.picture.pgm }
        let output = try CommandRunner.run(program.path, [modelFolder.path], input: input, timeout: 30)
        for row in Self.parse(output) where pictures.indices.contains(row.picture) {
            let (line, picture) = pictures[row.picture]
            let (left, right) = (picture.positionInScreenshot(row.left), picture.positionInScreenshot(row.right))
            guard left <= right else { continue }
            result[line].append(TextWord(text: row.text, span: left...right, confidence: row.confidence))
        }
        return result
    }

    struct Row: Equatable {
        let picture, left, right: Int
        let confidence: Double
        let text: String
    }

    static func parse(_ output: String) -> [Row] {
        output.split(separator: "\n").compactMap { row in
            let fields = row.split(separator: "\t", maxSplits: 4)
            guard fields.count == 5, let picture = Int(fields[0]), let left = Int(fields[1]), let right = Int(fields[2]),
                  let confidence = Double(fields[3]) else { return nil }
            return Row(picture: picture, left: left, right: right, confidence: confidence / 100, text: String(fields[4]))
        }
    }
}
