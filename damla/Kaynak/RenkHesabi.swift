import Foundation

/// 8 bitlik sRGB renk.
struct RGB: Hashable {
    let red: Int
    let green: Int
    let blue: Int

    init(red: Int, green: Int, blue: Int) {
        self.red = min(255, max(0, red))
        self.green = min(255, max(0, green))
        self.blue = min(255, max(0, blue))
    }

    init(r: Double, g: Double, b: Double) {
        self.init(red: Int((r * 255).rounded()), green: Int((g * 255).rounded()), blue: Int((b * 255).rounded()))
    }

    init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = Int(digits, radix: 16) else { return nil }
        self.init(red: value >> 16, green: value >> 8 & 255, blue: value & 255)
    }

    var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }

    /// WCAG göreli parlaklık.
    var luminance: Double {
        func linear(_ v: Int) -> Double {
            let c = Double(v) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func contrast(with other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    fileprivate var hue: Double {
        let r = Double(red), g = Double(green), b = Double(blue)
        let high = max(r, g, b), delta = high - min(r, g, b)
        guard delta > 0 else { return 0 }
        let sector: Double
        if high == r { sector = (g - b) / delta } else if high == g { sector = (b - r) / delta + 2 } else { sector = (r - g) / delta + 4 }
        return (sector * 60 + 360).truncatingRemainder(dividingBy: 360)
    }
}

enum ColorFormat: String, CaseIterable {
    case hex = "Hex", rgb = "RGB", hsb = "HSB", hsl = "HSL"

    func text(_ color: RGB) -> String {
        let high = Double(max(color.red, color.green, color.blue)) / 255
        let low = Double(min(color.red, color.green, color.blue)) / 255
        let hue = Int(color.hue.rounded()) % 360
        func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
        switch self {
        case .hex: return color.hex
        case .rgb: return "rgb(\(color.red), \(color.green), \(color.blue))"
        case .hsb:
            return "hsb(\(hue), \(percent(high > 0 ? (high - low) / high : 0)), \(percent(high)))"
        case .hsl:
            let light = (high + low) / 2
            let saturation = high == low ? 0 : (high - low) / (1 - abs(2 * light - 1))
            return "hsl(\(hue), \(percent(saturation)), \(percent(light)))"
        }
    }
}
