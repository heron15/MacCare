// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Compression
import Foundation

/// Reads files out of a ZIP archive without unpacking it to disk.
struct ZipArchive {
    private struct Entry {
        let method: UInt16
        let packedSize: Int
        let size: Int
        let offset: Int
    }

    /// A small archive can claim to hold far more than fits in memory.
    private static let maximumSize = 400_000_000

    private let data: Data
    private let entries: [String: Entry]

    var names: Set<String> { Set(entries.keys) }

    init(_ data: Data) throws {
        self.data = data
        entries = try Self.directory(of: data)
    }

    /// Nil when the archive has no such file.
    func file(_ name: String) throws -> Data? {
        guard let entry = entries[name] else { return nil }
        guard entry.size <= Self.maximumSize else { throw TextToolError("This file is too large.") }
        guard data.number(at: entry.offset, as: UInt32.self) == 0x0403_4b50,
              let nameLength = data.number(at: entry.offset + 26, as: UInt16.self),
              let extraLength = data.number(at: entry.offset + 28, as: UInt16.self),
              let packed = data.slice(entry.offset + 30 + Int(nameLength) + Int(extraLength), count: entry.packedSize) else { throw Self.damaged }
        switch entry.method {
        case 0: return packed
        case 8: return try Self.inflate(packed, size: entry.size)
        default: throw Self.damaged
        }
    }

    private static let damaged = TextToolError("This file is damaged.")

    private static func inflate(_ packed: Data, size: Int) throws -> Data {
        guard size > 0 else { return Data() }
        var result = Data(count: size)
        let written = result.withUnsafeMutableBytes { output in
            packed.withUnsafeBytes { input in
                compression_decode_buffer(
                    output.bindMemory(to: UInt8.self).baseAddress!, size, input.bindMemory(to: UInt8.self).baseAddress!, packed.count, nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written == size else { throw damaged }
        return result
    }

    private static func directory(of data: Data) throws -> [String: Entry] {
        // The end record is followed by a comment of at most 65535 bytes.
        let lowest = max(0, data.count - 22 - 65_535)
        guard data.count >= 22,
              let end = stride(from: data.count - 22, through: lowest, by: -1).first(where: { data.number(at: $0, as: UInt32.self) == 0x0605_4b50 }),
              let count = data.number(at: end + 10, as: UInt16.self), let start = data.number(at: end + 16, as: UInt32.self) else { throw damaged }

        var entries: [String: Entry] = [:]
        var position = Int(start)
        for _ in 0..<count {
            guard data.number(at: position, as: UInt32.self) == 0x0201_4b50,
                  let method = data.number(at: position + 10, as: UInt16.self),
                  let packedSize = data.number(at: position + 20, as: UInt32.self), let size = data.number(at: position + 24, as: UInt32.self),
                  let nameLength = data.number(at: position + 28, as: UInt16.self), let extraLength = data.number(at: position + 30, as: UInt16.self),
                  let commentLength = data.number(at: position + 32, as: UInt16.self), let offset = data.number(at: position + 42, as: UInt32.self),
                  let name = data.slice(position + 46, count: Int(nameLength)) else { throw damaged }
            entries[String(decoding: name, as: UTF8.self)] = Entry(method: method, packedSize: Int(packedSize), size: Int(size), offset: Int(offset))
            position += 46 + Int(nameLength) + Int(extraLength) + Int(commentLength)
        }
        return entries
    }
}

private extension Data {
    func slice(_ offset: Int, count: Int) -> Data? {
        guard offset >= 0, count >= 0, offset <= self.count, count <= self.count - offset else { return nil }
        return self[startIndex + offset..<startIndex + offset + count]
    }

    /// Little endian, as everything in a ZIP archive.
    func number<T: FixedWidthInteger>(at offset: Int, as type: T.Type) -> T? {
        slice(offset, count: MemoryLayout<T>.size)?.withUnsafeBytes { T(littleEndian: $0.loadUnaligned(as: T.self)) }
    }
}
