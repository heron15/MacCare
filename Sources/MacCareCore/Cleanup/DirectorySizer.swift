// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Darwin
import Foundation

enum DirectorySizer {
    private struct FileID: Hashable {
        let device: dev_t
        let inode: ino_t
    }

    /// Space used on disk. Does not follow symbolic links or enter other volumes,
    /// and counts hard-linked files once.
    static func size(of path: String) throws -> Int64 {
        guard let cPath = strdup(path) else { return 0 }
        defer { free(cPath) }
        var arguments: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        guard let stream = fts_open(&arguments, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return 0 }
        defer { fts_close(stream) }

        var total: Int64 = 0
        var seen: Set<FileID> = []
        var visited = 0
        while let entry = fts_read(stream) {
            visited += 1
            if visited.isMultiple(of: 1024) { try Task.checkCancellation() }

            switch Int32(entry.pointee.fts_info) {
            case FTS_F, FTS_D, FTS_SL, FTS_SLNONE, FTS_DEFAULT:
                guard let info = entry.pointee.fts_statp?.pointee else { continue }
                let isHardLinked = info.st_nlink > 1 && Int32(entry.pointee.fts_info) == FTS_F
                if isHardLinked, !seen.insert(FileID(device: info.st_dev, inode: info.st_ino)).inserted { continue }
                total += Int64(info.st_blocks) * 512
            default:
                continue
            }
        }
        return total
    }
}
