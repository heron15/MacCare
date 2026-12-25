// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Darwin
import Foundation

/// Per-process details from libproc. Most calls only work for the current user's processes
/// and return nil or an empty value otherwise.
enum ProcessInspector {
    static func executablePath(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }

    /// Memory as Activity Monitor reports it.
    static func memoryFootprint(of pid: pid_t) -> Int64? {
        var info = rusage_info_v4()
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return status == 0 ? Int64(clamping: info.ri_phys_footprint) : nil
    }

    static func workingDirectory(of pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        return path.isEmpty ? nil : path
    }

    static func arguments(of pid: pid_t) -> [String] {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return [] }
        return parseArguments(buffer.prefix(size))
    }

    /// Layout: argc, executable path, NUL padding, then argc NUL-terminated strings.
    /// Environment variables follow and are deliberately not read, as they may hold secrets.
    static func parseArguments(_ data: ArraySlice<UInt8>) -> [String] {
        let headerSize = MemoryLayout<Int32>.size
        guard data.count > headerSize else { return [] }
        let count = data.prefix(headerSize).reversed().reduce(0) { $0 << 8 | Int($1) }

        var rest = data.dropFirst(headerSize).drop { $0 != 0 }.drop { $0 == 0 }
        var arguments: [String] = []
        while arguments.count < count, !rest.isEmpty {
            let argument = rest.prefix { $0 != 0 }
            arguments.append(String(decoding: argument, as: UTF8.self))
            rest = rest.dropFirst(argument.count + 1)
        }
        return arguments
    }

    /// TCP ports the process is listening on.
    static func listeningPorts(of pid: pid_t) -> Set<Int> { Set(listeningSockets(of: pid).map(\.port)) }

    struct ListeningSocket: Hashable {
        let port: Int
        /// Only programs on this Mac can connect.
        let isLocalOnly: Bool
    }

    static func listeningSockets(of pid: pid_t) -> Set<ListeningSocket> {
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var descriptors = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride)
        let written = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &descriptors, Int32(descriptors.count * stride))
        guard written > 0 else { return [] }

        var sockets: Set<ListeningSocket> = []
        for descriptor in descriptors.prefix(Int(written) / stride)
        where descriptor.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var info = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, descriptor.proc_fd, PROC_PIDFDSOCKETINFO, &info, size) == size,
                  info.psi.soi_kind == Int32(SOCKINFO_TCP),
                  info.psi.soi_proto.pri_tcp.tcpsi_state == Int32(TSI_S_LISTEN) else { continue }
            let address = info.psi.soi_proto.pri_tcp.tcpsi_ini
            let port = Int(UInt16(bigEndian: UInt16(truncatingIfNeeded: address.insi_lport)))
            sockets.insert(ListeningSocket(port: port, isLocalOnly: isLoopback(address)))
        }
        return sockets
    }

    private static func isLoopback(_ address: in_sockinfo) -> Bool {
        if Int32(address.insi_vflag) & INI_IPV4 != 0 {
            return UInt32(bigEndian: address.insi_laddr.ina_46.i46a_addr4.s_addr) >> 24 == 127
        }
        return withUnsafeBytes(of: address.insi_laddr.ina_6) { bytes in
            bytes.dropLast().allSatisfy { $0 == 0 } && bytes.last == 1
        }
    }
}
