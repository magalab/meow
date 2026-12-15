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
    var fontName: String
    var fontSize: Double
    var enableLigatures: Bool
    var followFinderDirectory: Bool

    static let defaultHotkeyKeyCode: UInt32 = UInt32(kVK_ANSI_Grave)
    static let defaultHotkeyModifiers: UInt32 = UInt32(optionKey)

    static let `default` = QuickTerminalSettings(
        enabled: true,
        hotkeyKeyCode: defaultHotkeyKeyCode,
        hotkeyModifiers: defaultHotkeyModifiers,
        presentationStyle: .floating,
        autoDestroyDelay: .thirtySeconds,
        fontName: "",
        fontSize: 13,
        enableLigatures: false,
        followFinderDirectory: true
    )

    init(
        enabled: Bool = true,
        hotkeyKeyCode: UInt32 = defaultHotkeyKeyCode,
        hotkeyModifiers: UInt32 = defaultHotkeyModifiers,
        presentationStyle: QuickTerminalPresentationStyle = .floating,
        autoDestroyDelay: QuickTerminalAutoDestroyDelay = .thirtySeconds,
        fontName: String = "",
        fontSize: Double = 13,
        enableLigatures: Bool = false,
        followFinderDirectory: Bool = true
    ) {
        self.enabled = enabled
        self.hotkeyKeyCode = hotkeyKeyCode
        self.hotkeyModifiers = hotkeyModifiers
        self.presentationStyle = presentationStyle
        self.autoDestroyDelay = autoDestroyDelay
        self.fontName = fontName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.fontSize = min(max(fontSize, 11), 20)
        self.enableLigatures = enableLigatures
        self.followFinderDirectory = followFinderDirectory
    }

    private enum CodingKeys: String, CodingKey {
        case enabled
        case hotkeyKeyCode
        case hotkeyModifiers
        case presentationStyle
        case autoDestroyDelay
        case fontName
        case fontSize
        case enableLigatures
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
        fontName = (try container.decodeIfPresent(String.self, forKey: .fontName) ?? defaults.fontName)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let decodedFontSize = try container.decodeIfPresent(Double.self, forKey: .fontSize) ?? defaults.fontSize
        fontSize = min(max(decodedFontSize, 11), 20)
        enableLigatures = try container.decodeIfPresent(Bool.self, forKey: .enableLigatures) ?? defaults.enableLigatures
        followFinderDirectory = try container.decodeIfPresent(
            Bool.self,
            forKey: .followFinderDirectory
        ) ?? defaults.followFinderDirectory
    }
}
