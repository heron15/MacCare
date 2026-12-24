// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Darwin

/// Reads the kernel's byte counters. Takes well under a millisecond and starts no other program.
/// The values wrap at 32 bits, see `NetworkMeter`.
public enum NetworkInterfaces {
    /// Counters of the real network ports: Wi-Fi, Ethernet and mobile data. VPN tunnels and bridges are left out,
    /// because their traffic also passes through a real port and would count twice.
    public static func readCounters() -> [String: NetworkCounters] {
        var mib = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&mib, u_int(mib.count), nil, &size, nil, 0) == 0, size > 0 else { return [:] }
        // Leave room for a port that appears between the two calls.
        size += 1024
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, u_int(mib.count), &buffer, &size, nil, 0) == 0 else { return [:] }

        var result: [String: NetworkCounters] = [:]
        buffer.withUnsafeBytes { bytes in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= size {
                // Every message starts with its length, version and type.
                let length = Int(bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                let type = Int32(bytes.load(fromByteOffset: offset + 3, as: UInt8.self))
                guard length > 0 else { break }
                defer { offset += length }
                guard type == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= size else { continue }

                let message = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                guard let name = name(of: message.ifm_index), isRealPort(name) else { continue }
                result[name] = NetworkCounters(received: message.ifm_data.ifi_ibytes, sent: message.ifm_data.ifi_obytes)
            }
        }
        return result
    }

    static func isRealPort(_ name: String) -> Bool {
        ["en", "pdp_ip"].contains { name.hasPrefix($0) && name.dropFirst($0.count).allSatisfy(\.isNumber) }
    }

    private static func name(of index: UInt16) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
        guard if_indextoname(UInt32(index), &buffer) != nil else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
    }
}
