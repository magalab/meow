import Carbon
import Foundation

struct HotkeySettings: Codable, Equatable, Sendable {
    var launcherKeyCode: UInt32
    var launcherModifiers: UInt32
    var finderKeyCode: UInt32
    var finderModifiers: UInt32
    var translateKeyCode: UInt32
    var translateModifiers: UInt32
    var textActionsKeyCode: UInt32
    var textActionsModifiers: UInt32
    var colorPickerKeyCode: UInt32
    var colorPickerModifiers: UInt32
    var aiChatKeyCode: UInt32
    var aiChatModifiers: UInt32

    static let defaultColorPickerKeyCode: UInt32 = UInt32(kVK_ANSI_C)
    static let defaultColorPickerModifiers: UInt32 = UInt32(optionKey | shiftKey)
    static let defaultAIChatKeyCode: UInt32 = UInt32(kVK_ANSI_A)
    static let defaultAIChatModifiers: UInt32 = UInt32(optionKey | shiftKey)

    init(
        launcherKeyCode: UInt32,
        launcherModifiers: UInt32,
        finderKeyCode: UInt32,
        finderModifiers: UInt32,
        translateKeyCode: UInt32,
        translateModifiers: UInt32,
        textActionsKeyCode: UInt32,
        textActionsModifiers: UInt32,
        colorPickerKeyCode: UInt32 = defaultColorPickerKeyCode,
        colorPickerModifiers: UInt32 = defaultColorPickerModifiers,
        aiChatKeyCode: UInt32 = defaultAIChatKeyCode,
        aiChatModifiers: UInt32 = defaultAIChatModifiers
    ) {
        self.launcherKeyCode = launcherKeyCode
        self.launcherModifiers = launcherModifiers
        self.finderKeyCode = finderKeyCode
        self.finderModifiers = finderModifiers
        self.translateKeyCode = translateKeyCode
        self.translateModifiers = translateModifiers
        self.textActionsKeyCode = textActionsKeyCode
        self.textActionsModifiers = textActionsModifiers
        self.colorPickerKeyCode = colorPickerKeyCode
        self.colorPickerModifiers = colorPickerModifiers
        self.aiChatKeyCode = aiChatKeyCode
        self.aiChatModifiers = aiChatModifiers
    }

    static let `default` = HotkeySettings(
        launcherKeyCode: 49,
        launcherModifiers: 2048,
        finderKeyCode: 14,
        finderModifiers: 2048,
        translateKeyCode: 2,
        translateModifiers: 2048,
        textActionsKeyCode: 7,
        textActionsModifiers: 2048,
        colorPickerKeyCode: defaultColorPickerKeyCode,
        colorPickerModifiers: defaultColorPickerModifiers,
        aiChatKeyCode: defaultAIChatKeyCode,
        aiChatModifiers: defaultAIChatModifiers
    )
}
