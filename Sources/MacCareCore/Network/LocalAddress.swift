// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Darwin

/// Address other devices in the same Wi-Fi or Ethernet network can use to reach this Mac.
public enum LocalAddress {
    public static func current() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }

        var addresses: [(port: String, address: String)] = []
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let info = entry?.pointee, let address = info.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  Int32(info.ifa_flags) & (IFF_UP | IFF_RUNNING) == IFF_UP | IFF_RUNNING else { continue }
            let name = String(cString: info.ifa_name)
            guard NetworkInterfaces.isRealPort(name) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            addresses.append((name, String(decoding: host.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)))
        }
        // An address macOS gave itself, because the network has none to offer, reaches nobody.
        return addresses.filter { !$0.address.hasPrefix("169.254.") }.min { $0.port < $1.port }?.address
    }
}
