import AppKit
import CoreText
import Foundation
import SwiftTerm
import SwiftUI

@MainActor
final class QuickTerminalSession: NSObject, ObservableObject {
    @Published private(set) var currentDirectoryPath: String
    @Published private(set) var terminalTitle: String = ""
    @Published var isPinned: Bool = false
    @Published private(set) var liveFontSize: Double

    let terminalView: LocalProcessTerminalView
    var onProcessExited: (() -> Void)?

    private var fontName: String
    private var enableLigatures: Bool
    private var hasStartedProcess = false
    private var isTerminated = false
    private var exitMonitor: DispatchSourceProcess?

    init(
        initialDirectory: String,
        fontName: String = "",
        fontSize: Double,
        enableLigatures: Bool = false,
        theme: AppTheme,
        colorScheme: ColorSchemeMode
    ) {
        self.currentDirectoryPath = initialDirectory
        self.fontName = fontName
        self.liveFontSize = min(max(fontSize, 11), 20)
        self.enableLigatures = enableLigatures
        self.terminalView = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 760, height: 420))
        super.init()

        terminalView.processDelegate = self
        terminalView.optionAsMetaKey = true
        hideLegacyScroller()
        applyAppearance(theme: theme, colorScheme: colorScheme)
        applyFont(size: liveFontSize)
    }

    var displayDirectoryName: String {
        let home = NSHomeDirectory()
        if currentDirectoryPath == home {
            return "~"
        }
        if currentDirectoryPath.hasPrefix(home + "/") {
            let relative = String(currentDirectoryPath.dropFirst(home.count))
            let components = relative.split(separator: "/")
            if components.count > 2 {
                return "~/…/\(components.suffix(2).joined(separator: "/"))"
            }
            return "~\(relative)"
        }
        let url = URL(fileURLWithPath: currentDirectoryPath)
        return url.lastPathComponent.isEmpty ? currentDirectoryPath : url.lastPathComponent
    }

    func startIfNeeded() {
        guard !hasStartedProcess, !isTerminated else { return }
        hasStartedProcess = true

        let shellPath = Self.resolveUserShell()
        let shellName = URL(fileURLWithPath: shellPath).lastPathComponent
        let env = Self.buildEnvironment(shellPath: shellPath)
        terminalView.startProcess(
            executable: shellPath,
            args: [],
            environment: env,
            execName: "-\(shellName)",
            currentDirectory: currentDirectoryPath
        )
        monitorProcessExit(pid: terminalView.process.shellPid)
    }

    private func monitorProcessExit(pid: pid_t) {
        guard pid > 0 else { return }
        exitMonitor?.cancel()
        let source = DispatchSource.makeProcessSource(
            identifier: pid,
            eventMask: .exit,
            queue: .main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.isTerminated else { return }
                self.exitMonitor?.cancel()
                self.exitMonitor = nil
                self.onProcessExited?()
            }
        }
        exitMonitor = source
        source.resume()
    }

    func focusTerminal() {
        terminalView.window?.makeFirstResponder(terminalView)
    }

    func clearScreen() {
        guard !isTerminated else { return }
        terminalView.getTerminal().resetToInitialState()
        terminalView.send(txt: "\u{000C}")
    }

    func adjustFontSize(delta: Double) {
        let next = min(max(liveFontSize + delta, 11), 24)
        guard next != liveFontSize else { return }
        liveFontSize = next
        applyFont(size: next)
    }

    func setFontSize(_ size: Double) {
        let clamped = min(max(size, 11), 24)
        guard clamped != liveFontSize else { return }
        liveFontSize = clamped
        applyFont(size: clamped)
    }

    func updateFont(name: String, size: Double, enableLigatures: Bool) {
        let clamped = min(max(size, 11), 24)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedName != fontName || clamped != liveFontSize || enableLigatures != self.enableLigatures else {
            return
        }
        fontName = trimmedName
        liveFontSize = clamped
        self.enableLigatures = enableLigatures
        applyFont(size: clamped)
    }

    func applyAppearance(theme: AppTheme, colorScheme: ColorSchemeMode) {
        let isDark = colorScheme == .dark
        let bg = Self.surfaceNSColor(isDark: isDark)
        let fg = isDark
            ? NSColor(srgbRed: 0.92, green: 0.93, blue: 0.95, alpha: 1)
            : NSColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 1)
        let accent = Self.accentNSColor(for: theme, isDark: isDark)

        terminalView.nativeBackgroundColor = bg
        terminalView.nativeForegroundColor = fg
        terminalView.caretColor = accent
        terminalView.selectedTextBackgroundColor = accent.withAlphaComponent(isDark ? 0.32 : 0.22)
        terminalView.installColors(Self.ansiPalette(isDark: isDark))
        hideLegacyScroller()
    }

    func terminateAndCleanup() {
        guard !isTerminated else { return }
        isTerminated = true
        exitMonitor?.cancel()
        exitMonitor = nil
        onProcessExited = nil
        terminalView.processDelegate = nil
        if hasStartedProcess {
            let pid = terminalView.process.shellPid
            if pid > 0 {
                kill(-pid, SIGHUP)
            }
            terminalView.terminate()
        }
    }

    private func hideLegacyScroller() {
        for subview in terminalView.subviews where subview is NSScroller {
            subview.isHidden = true
            subview.alphaValue = 0
        }
    }

    private func applyFont(size: Double) {
        terminalView.font = Self.resolveFont(
            name: fontName,
            size: CGFloat(size),
            enableLigatures: enableLigatures
        )
    }

    static func surfaceNSColor(isDark: Bool) -> NSColor {
        isDark
            ? NSColor(srgbRed: 0.106, green: 0.114, blue: 0.137, alpha: 1)
            : NSColor(srgbRed: 0.969, green: 0.969, blue: 0.976, alpha: 1)
    }

    private static func accentNSColor(for theme: AppTheme, isDark: Bool) -> NSColor {
        let palette = MeowTheme.palette(theme: theme, scheme: isDark ? .dark : .light)
        return NSColor(palette.preferencesAccent)
    }

    static func availableMonospacedFontFamilies() -> [String] {
        let manager = NSFontManager.shared
        return manager.availableFontFamilies
            .filter { family in
                guard let font = manager.font(
                    withFamily: family,
                    traits: [],
                    weight: 5,
                    size: 13
                ) else {
                    return false
                }
                return font.isFixedPitch
            }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func resolveFont(name: String, size: CGFloat, enableLigatures: Bool) -> NSFont {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseFont: NSFont
        if trimmed.isEmpty {
            baseFont = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        } else if let familyFont = NSFontManager.shared.font(
            withFamily: trimmed,
            traits: [],
            weight: 5,
            size: size
        ) {
            baseFont = familyFont
        } else if let namedFont = NSFont(name: trimmed, size: size) {
            baseFont = namedFont
        } else {
            baseFont = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        }

        let ligatureSelector = enableLigatures ? kCommonLigaturesOnSelector : kCommonLigaturesOffSelector
        let contextualSelector = enableLigatures ? kContextualAlternatesOnSelector : kContextualAlternatesOffSelector
        let featureSettings: [[NSFontDescriptor.FeatureKey: Int]] = [
            [
                .typeIdentifier: kLigaturesType,
                .selectorIdentifier: ligatureSelector,
            ],
            [
                .typeIdentifier: kContextualAlternatesType,
                .selectorIdentifier: contextualSelector,
            ],
        ]
        let descriptor = baseFont.fontDescriptor.addingAttributes([
            .featureSettings: featureSettings,
        ])
        return NSFont(descriptor: descriptor, size: size) ?? baseFont
    }

    private static func ansiPalette(isDark: Bool) -> [SwiftTerm.Color] {
        let hexColors: [UInt32] = isDark
            ? [
                0x2B2F3A, 0xFF6B6B, 0x4EC98F, 0xF5C26B,
                0x64A8FF, 0xC68BFF, 0x56D4DD, 0xD8DEE9,
                0x6C7385, 0xFF8585, 0x6BE0A8, 0xFFD584,
                0x85BDFF, 0xD7A8FF, 0x7AE5EE, 0xF5F7FA,
            ]
            : [
                0x24292F, 0xCF222E, 0x1A7F37, 0x9A6700,
                0x0969DA, 0x8250DF, 0x1B7C83, 0x6E7781,
                0x57606A, 0xE53935, 0x2DA44E, 0xBF8700,
                0x218BFF, 0xA475F9, 0x3192AA, 0x1F2328,
            ]
        return hexColors.map { hex in
            let r = UInt16((hex >> 16) & 0xFF) * 257
            let g = UInt16((hex >> 8) & 0xFF) * 257
            let b = UInt16(hex & 0xFF) * 257
            return SwiftTerm.Color(red: r, green: g, blue: b)
        }
    }

    static func resolveUserShell() -> String {
        if let envShell = ProcessInfo.processInfo.environment["SHELL"],
           !envShell.isEmpty,
           FileManager.default.isExecutableFile(atPath: envShell)
        {
            return envShell
        }
        return "/bin/zsh"
    }

    static func buildEnvironment(shellPath: String) -> [String] {
        var env = ProcessInfo.processInfo.environment
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["SHELL"] = shellPath
        if env["LANG"] == nil {
            env["LANG"] = "en_US.UTF-8"
        }
        if env["LC_ALL"] == nil, env["LC_CTYPE"] == nil {
            env["LC_CTYPE"] = "UTF-8"
        }
        return env.map { "\($0.key)=\($0.value)" }
    }

    static func resolveInitialDirectory(followFinder: Bool) -> String {
        if followFinder,
           NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder",
           let finderPath = activeFinderDirectoryPath(),
           FileManager.default.fileExists(atPath: finderPath)
        {
            return finderPath
        }
        return NSHomeDirectory()
    }

    private static func activeFinderDirectoryPath() -> String? {
        let source = """
        tell application "Finder"
            if (count of windows) > 0 then
                return POSIX path of (target of front window as alias)
            end if
        end tell
        """
        guard let script = NSAppleScript(source: source) else { return nil }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        guard error == nil, let raw = result.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return raw.hasSuffix("/") && raw.count > 1 ? String(raw.dropLast()) : raw
    }
}

extension QuickTerminalSession: LocalProcessTerminalViewDelegate {
    nonisolated func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    nonisolated func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        Task { @MainActor [weak self] in
            self?.terminalTitle = title
        }
    }

    nonisolated func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        guard let directory, !directory.isEmpty else { return }
        Task { @MainActor [weak self] in
            if let url = URL(string: directory), url.isFileURL {
                self?.currentDirectoryPath = url.path
            } else if directory.hasPrefix("/") {
                self?.currentDirectoryPath = directory
            }
        }
    }

    nonisolated func processTerminated(source: TerminalView, exitCode: Int32?) {
        Task { @MainActor [weak self] in
            guard let self, !self.isTerminated else { return }
            self.onProcessExited?()
        }
    }
}

enum ColorSchemeMode: Equatable {
    case light
    case dark

    @MainActor
    static var current: ColorSchemeMode {
        let match = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        return match == .darkAqua ? .dark : .light
    }
}
