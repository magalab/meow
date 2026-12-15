import Carbon
import Foundation

struct ScratchpadSettings: Codable, Equatable, Sendable {
    var enabled: Bool
    var hotkeyKeyCode: UInt32
    var hotkeyModifiers: UInt32
    var fontSize: Double
    var useMonospacedFont: Bool

    static let defaultHotkeyKeyCode: UInt32 = UInt32(kVK_ANSI_N)
    static let defaultHotkeyModifiers: UInt32 = UInt32(optionKey)

    static let `default` = ScratchpadSettings(
        enabled: true,
        hotkeyKeyCode: defaultHotkeyKeyCode,
        hotkeyModifiers: defaultHotkeyModifiers,
        fontSize: 13.5,
        useMonospacedFont: true
    )

    init(
        enabled: Bool = true,
        hotkeyKeyCode: UInt32 = defaultHotkeyKeyCode,
        hotkeyModifiers: UInt32 = defaultHotkeyModifiers,
        fontSize: Double = 13.5,
        useMonospacedFont: Bool = true
    ) {
        self.enabled = enabled
        self.hotkeyKeyCode = hotkeyKeyCode
        self.hotkeyModifiers = hotkeyModifiers
        self.fontSize = min(max(fontSize, 11), 22)
        self.useMonospacedFont = useMonospacedFont
    }

    private enum CodingKeys: String, CodingKey {
        case enabled
        case hotkeyKeyCode
        case hotkeyModifiers
        case fontSize
        case useMonospacedFont
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.default
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? defaults.enabled
        hotkeyKeyCode = try container.decodeIfPresent(UInt32.self, forKey: .hotkeyKeyCode) ?? defaults.hotkeyKeyCode
        hotkeyModifiers = try container.decodeIfPresent(UInt32.self, forKey: .hotkeyModifiers) ?? defaults.hotkeyModifiers
        let decodedSize = try container.decodeIfPresent(Double.self, forKey: .fontSize) ?? defaults.fontSize
        fontSize = min(max(decodedSize, 11), 22)
        useMonospacedFont = try container.decodeIfPresent(Bool.self, forKey: .useMonospacedFont) ?? defaults.useMonospacedFont
    }
}
