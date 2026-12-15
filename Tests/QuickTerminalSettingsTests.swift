import AppKit
import Foundation
import Testing
#if MEOW_VOICE
@testable import Miao
#else
@testable import Meow
#endif

@Suite("QuickTerminalSettingsTests")
struct QuickTerminalSettingsTests {
    @Test("Quick terminal settings encode, decode, and clamp font size")
    func codableRoundTripAndClamping() throws {
        let original = QuickTerminalSettings(
            enabled: true,
            hotkeyKeyCode: 50,
            hotkeyModifiers: 2048,
            presentationStyle: .dropDown,
            autoDestroyDelay: .oneMinute,
            fontName: "  Menlo  ",
            fontSize: 42,
            enableLigatures: true,
            followFinderDirectory: false
        )
        #expect(original.fontSize == 20)
        #expect(original.fontName == "Menlo")
        #expect(original.enableLigatures == true)

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(QuickTerminalSettings.self, from: data)
        #expect(decoded == original)
    }

    @Test("Legacy AppSettings JSON without quickTerminal decodes with defaults")
    func decodesDefaultsWhenMissingFromLegacyAppSettings() throws {
        let legacyJSON = Data("{}".utf8)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: legacyJSON)
        #expect(decoded.quickTerminal == .default)
        #expect(decoded.quickTerminal.presentationStyle == .floating)
        #expect(decoded.quickTerminal.autoDestroyDelay == .thirtySeconds)
        #expect(decoded.quickTerminal.fontName.isEmpty)
        #expect(decoded.quickTerminal.enableLigatures == false)
    }

    @Test("Quick terminal font resolution supports system default, custom family, and ligatures toggle")
    @MainActor
    func resolvesFontWithAndWithoutLigatures() {
        let systemFont = QuickTerminalSession.resolveFont(name: "", size: 13, enableLigatures: false)
        #expect(systemFont.pointSize == 13)

        let customFont = QuickTerminalSession.resolveFont(name: "Menlo", size: 15, enableLigatures: true)
        #expect(customFont.pointSize == 15)
        #expect(customFont.familyName == "Menlo")

        let fallbackFont = QuickTerminalSession.resolveFont(name: "NonExistentFontXYZ", size: 14, enableLigatures: false)
        #expect(fallbackFont.pointSize == 14)
    }

    @Test("Quick terminal display directory shortens home and deep paths")
    @MainActor
    func formatsDisplayDirectory() {
        let home = NSHomeDirectory()
        let homeSession = QuickTerminalSession(
            initialDirectory: home,
            fontSize: 13,
            theme: .gingerCat,
            colorScheme: .dark
        )
        #expect(homeSession.displayDirectoryName == "~")
        homeSession.terminateAndCleanup()

        let deepSession = QuickTerminalSession(
            initialDirectory: "\(home)/a/b/c/meow",
            fontSize: 13,
            theme: .gingerCat,
            colorScheme: .dark
        )
        #expect(deepSession.displayDirectoryName == "~/…/c/meow")
        deepSession.terminateAndCleanup()
    }

    @Test("Quick terminal targetFrame positions floating and dropDown styles within screen")
    @MainActor
    func targetFrameGeometry() throws {
        let screen = try #require(NSScreen.main ?? NSScreen.screens.first)
        let floating = QuickTerminalService.targetFrame(for: .floating, on: screen)
        let dropDown = QuickTerminalService.targetFrame(for: .dropDown, on: screen)

        #expect(floating.width >= 620)
        #expect(floating.height >= 380)
        #expect(dropDown.width >= 640 && dropDown.width <= 920)
        #expect(abs(dropDown.maxY - screen.visibleFrame.maxY) <= 1)
    }
}
