// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

/// What an Android phone with Wireless debugging announces in the network.
struct WirelessService: Equatable {
    static let connectType = "_adb-tls-connect"
    static let pairingType = "_adb-tls-pairing"

    let name: String
    let type: String
    /// `192.168.0.5:37123`
    let address: String

    var isPairing: Bool { type.hasPrefix(Self.pairingType) }
    var isConnecting: Bool { type.hasPrefix(Self.connectType) }

    /// Reads `adb mdns services`: a name, a type and an address in every line.
    static func parse(_ output: String) -> [WirelessService] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            guard let match = line.firstMatch(of: /^(\S+)\s+(_adb[a-z-]*\._tcp\.?)\s+(\d{1,3}(?:\.\d{1,3}){3}:\d{1,5})\s*$/) else { return nil }
            return WirelessService(name: String(match.output.1), type: String(match.output.2), address: String(match.output.3))
        }
    }

    /// `adb-R58N123-aBcDeF` in `adb-R58N123-aBcDeF._adb-tls-connect._tcp`.
    static func name(inSerial serial: String) -> String? {
        serial.firstRange(of: "." + connectType).map { String(serial[..<$0.lowerBound]) }
    }
}

public struct PairedPhone: Sendable, Equatable {
    /// Stays the same when the phone gets another address. Old versions of `adb` do not tell it.
    public let name: String?
}

/// The code Android scans under Wireless debugging, Pair device with QR code. Made anew each time.
public struct PairingCode: Sendable, Equatable {
    let name: String
    let password: String

    public init() {
        // Neither may hold a character with a meaning in the QR code.
        let letters = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789"
        func random(_ count: Int) -> String {
            var generator = SystemRandomNumberGenerator()
            return String((0..<count).map { _ in letters.randomElement(using: &generator)! })
        }
        name = "maccare-" + random(8)
        password = random(12)
    }

    /// The same form as a Wi-Fi code, with a type only Android's settings understand.
    public var text: String { "WIFI:T:ADB;S:\(name);P:\(password);;" }
}
