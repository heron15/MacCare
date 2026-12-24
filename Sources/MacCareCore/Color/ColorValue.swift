// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// An sRGB colour and the ways developers and designers write it.
public struct ColorValue: Codable, Hashable, Sendable, Identifiable {
    public let red, green, blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Components from 0 to 1. Values outside that range, from wide-gamut screens, are clamped.
    public init(red: Double, green: Double, blue: Double) {
        func byte(_ value: Double) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
        self.init(red: byte(red), green: byte(green), blue: byte(blue))
    }

    public var id: String { hex }
    public var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }

    public struct Format: Sendable, Identifiable {
        public let name: String
        public let text: String
        public var id: String { name }
    }

    public var formats: [Format] {
        let hsl = hsl, hsb = hsb
        func number(_ byte: UInt8) -> String { String(format: "%.3f", Double(byte) / 255) }
        return [
            Format(name: "HEX", text: hex),
            Format(name: "RGB", text: "rgb(\(red), \(green), \(blue))"),
            Format(name: "HSL", text: "hsl(\(hsl.0), \(hsl.1)%, \(hsl.2)%)"),
            Format(name: "HSB", text: "\(hsb.0)°, \(hsb.1)%, \(hsb.2)%"),
            Format(name: "Flutter", text: "Color(0xFF\(hex.dropFirst()))"),
            Format(name: "SwiftUI", text: "Color(red: \(number(red)), green: \(number(green)), blue: \(number(blue)))"),
        ]
    }

    private var components: (max: Double, min: Double, hue: Double) {
        let r = Double(red) / 255, g = Double(green) / 255, b = Double(blue) / 255
        let high = max(r, g, b), low = min(r, g, b), range = high - low
        guard range > 0 else { return (high, low, 0) }
        let sector: Double = switch high {
        case r: ((g - b) / range).truncatingRemainder(dividingBy: 6)
        case g: (b - r) / range + 2
        default: (r - g) / range + 4
        }
        return (high, low, sector < 0 ? sector * 60 + 360 : sector * 60)
    }

    private var hsl: (Int, Int, Int) {
        let (high, low, hue) = components
        let lightness = (high + low) / 2
        let saturation = high == low ? 0 : (high - low) / (1 - abs(2 * lightness - 1))
        return (Self.degrees(hue), Self.percent(saturation), Self.percent(lightness))
    }

    private var hsb: (Int, Int, Int) {
        let (high, low, hue) = components
        return (Self.degrees(hue), Self.percent(high == 0 ? 0 : (high - low) / high), Self.percent(high))
    }

    private static func degrees(_ value: Double) -> Int { Int(value.rounded()) % 360 }
    private static func percent(_ value: Double) -> Int { Int((value * 100).rounded()) }
}
