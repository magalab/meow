import AppKit
import Foundation
import SwiftUI

enum ColorCopyFormat: String, CaseIterable, Identifiable, Sendable {
    case hex
    case rgb
    case hsl
    case swiftUI

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hex: return "HEX"
        case .rgb: return "RGB"
        case .hsl: return "HSL"
        case .swiftUI: return "SwiftUI"
        }
    }
}

struct SampledColor: Codable, Equatable, Identifiable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    var id: String { hexString }

    init(red: Double, green: Double, blue: Double) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
    }

    init?(nsColor: NSColor) {
        guard let srgb = nsColor.usingColorSpace(.sRGB) else { return nil }
        self.init(
            red: Double(srgb.redComponent),
            green: Double(srgb.greenComponent),
            blue: Double(srgb.blueComponent)
        )
    }

    var redByte: Int { Int((red * 255).rounded()) }
    var greenByte: Int { Int((green * 255).rounded()) }
    var blueByte: Int { Int((blue * 255).rounded()) }

    var hexString: String {
        String(format: "#%02X%02X%02X", redByte, greenByte, blueByte)
    }

    var rgbString: String {
        "rgb(\(redByte), \(greenByte), \(blueByte))"
    }

    var hslString: String {
        let maxVal = max(red, green, blue)
        let minVal = min(red, green, blue)
        let delta = maxVal - minVal
        let lightness = (maxVal + minVal) / 2

        let saturation: Double
        if delta == 0 {
            saturation = 0
        } else {
            saturation = delta / (1 - abs(2 * lightness - 1))
        }

        let hue: Double
        if delta == 0 {
            hue = 0
        } else if maxVal == red {
            hue = 60 * (((green - blue) / delta).truncatingRemainder(dividingBy: 6))
        } else if maxVal == green {
            hue = 60 * (((blue - red) / delta) + 2)
        } else {
            hue = 60 * (((red - green) / delta) + 4)
        }
        let normalizedHue = hue < 0 ? hue + 360 : hue
        return String(
            format: "hsl(%d, %d%%, %d%%)",
            Int(normalizedHue.rounded()) % 360,
            Int((saturation * 100).rounded()),
            Int((lightness * 100).rounded())
        )
    }

    var swiftUIString: String {
        String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", red, green, blue)
    }

    func formatted(as format: ColorCopyFormat) -> String {
        switch format {
        case .hex: return hexString
        case .rgb: return rgbString
        case .hsl: return hslString
        case .swiftUI: return swiftUIString
        }
    }

    var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }

    var relativeLuminance: Double {
        0.2126 * red + 0.7152 * green + 0.0722 * blue
    }
}

final class SampledColorHistoryStore {
    private let defaults: UserDefaults
    private let key = "meow.colorPicker.recentColors"
    private let maximumCount: Int

    init(defaults: UserDefaults = .standard, maximumCount: Int = 10) {
        self.defaults = defaults
        self.maximumCount = maximumCount
    }

    func load() -> [SampledColor] {
        guard let data = defaults.data(forKey: key),
              let colors = try? JSONDecoder().decode([SampledColor].self, from: data)
        else { return [] }
        return colors
    }

    @discardableResult
    func record(_ color: SampledColor) -> [SampledColor] {
        var colors = load().filter { $0.hexString != color.hexString }
        colors.insert(color, at: 0)
        if colors.count > maximumCount {
            colors = Array(colors.prefix(maximumCount))
        }
        if let data = try? JSONEncoder().encode(colors) {
            defaults.set(data, forKey: key)
        }
        return colors
    }
}
