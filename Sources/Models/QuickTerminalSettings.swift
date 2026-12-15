import Carbon
import Foundation

enum QuickTerminalPresentationStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case floating
    case dropDown

    var id: String { rawValue }
}

enum QuickTerminalAutoDestroyDelay: Int, Codable, CaseIterable, Identifiable, Sendable {
    case immediate = 0
    case thirtySeconds = 30
    case oneMinute = 60
    case fiveMinutes = 300

    var id: Int { rawValue }

    var seconds: TimeInterval {
        TimeInterval(rawValue)
    }
}

struct QuickTerminalSettings: Codable, Equatable, Sendable {
    var enabled: Bool
    var hotkeyKeyCode: UInt32
    var hotkeyModifiers: UInt32
    var presentationStyle: QuickTerminalPresentationStyle
    var autoDestroyDelay: QuickTerminalAutoDestroyDelay
    var fontSize: Double
    var followFinderDirectory: Bool

    static let defaultHotkeyKeyCode: UInt32 = UInt32(kVK_ANSI_Grave)
    static let defaultHotkeyModifiers: UInt32 = UInt32(optionKey)

    static let `default` = QuickTerminalSettings(
        enabled: true,
        hotkeyKeyCode: defaultHotkeyKeyCode,
        hotkeyModifiers: defaultHotkeyModifiers,
        presentationStyle: .floating,
        autoDestroyDelay: .thirtySeconds,
        fontSize: 13,
        followFinderDirectory: true
    )

    init(
        enabled: Bool = true,
        hotkeyKeyCode: UInt32 = defaultHotkeyKeyCode,
        hotkeyModifiers: UInt32 = defaultHotkeyModifiers,
        presentationStyle: QuickTerminalPresentationStyle = .floating,
        autoDestroyDelay: QuickTerminalAutoDestroyDelay = .thirtySeconds,
        fontSize: Double = 13,
        followFinderDirectory: Bool = true
    ) {
        self.enabled = enabled
        self.hotkeyKeyCode = hotkeyKeyCode
        self.hotkeyModifiers = hotkeyModifiers
        self.presentationStyle = presentationStyle
        self.autoDestroyDelay = autoDestroyDelay
        self.fontSize = min(max(fontSize, 11), 20)
        self.followFinderDirectory = followFinderDirectory
    }

    private enum CodingKeys: String, CodingKey {
        case enabled
        case hotkeyKeyCode
        case hotkeyModifiers
        case presentationStyle
        case autoDestroyDelay
        case fontSize
        case followFinderDirectory
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.default
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? defaults.enabled
        hotkeyKeyCode = try container.decodeIfPresent(UInt32.self, forKey: .hotkeyKeyCode) ?? defaults.hotkeyKeyCode
        hotkeyModifiers = try container.decodeIfPresent(UInt32.self, forKey: .hotkeyModifiers) ?? defaults.hotkeyModifiers
        presentationStyle = try container.decodeIfPresent(
            QuickTerminalPresentationStyle.self,
            forKey: .presentationStyle
        ) ?? defaults.presentationStyle
        autoDestroyDelay = try container.decodeIfPresent(
            QuickTerminalAutoDestroyDelay.self,
            forKey: .autoDestroyDelay
        ) ?? defaults.autoDestroyDelay
        let decodedFontSize = try container.decodeIfPresent(Double.self, forKey: .fontSize) ?? defaults.fontSize
        fontSize = min(max(decodedFontSize, 11), 20)
        followFinderDirectory = try container.decodeIfPresent(
            Bool.self,
            forKey: .followFinderDirectory
        ) ?? defaults.followFinderDirectory
    }
}
