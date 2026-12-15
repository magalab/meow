import AppKit
import SwiftUI

@MainActor
final class QuickTerminalService: NSObject {
    private var panel: QuickTerminalPanel?
    private var session: QuickTerminalSession?
    private var autoDestroyTask: Task<Void, Never>?
    private var currentSettings: QuickTerminalSettings = .default
    private var currentTheme: AppTheme = .gingerCat
    private var isVisible = false

    var hasActiveSession: Bool {
        session != nil
    }

    func toggle(settings: QuickTerminalSettings, theme: AppTheme) {
        currentSettings = settings
        currentTheme = theme
        guard settings.enabled else {
            destroySession()
            return
        }

        if isVisible, let panel, panel.isVisible {
            if session?.isPinned == true, !panel.isKeyWindow {
                NSApp.activate(ignoringOtherApps: true)
                panel.makeKeyAndOrderFront(nil)
                session?.focusTerminal()
            } else {
                hide(allowAutoDestroy: true)
            }
        } else {
            show(settings: settings, theme: theme)
        }
    }

    func show(settings: QuickTerminalSettings, theme: AppTheme) {
        currentSettings = settings
        currentTheme = theme
        guard settings.enabled else { return }

        cancelAutoDestroy()

        let activeSession: QuickTerminalSession
        let isFreshSession: Bool
        if let existing = session {
            activeSession = existing
            isFreshSession = false
        } else {
            let initialDir = QuickTerminalSession.resolveInitialDirectory(
                followFinder: settings.followFinderDirectory
            )
            let created = QuickTerminalSession(
                initialDirectory: initialDir,
                fontName: settings.fontName,
                fontSize: settings.fontSize,
                enableLigatures: settings.enableLigatures,
                theme: theme,
                colorScheme: ColorSchemeMode.current
            )
            created.onProcessExited = { [weak self] in
                self?.destroySession()
            }
            session = created
            activeSession = created
            isFreshSession = true
        }

        let targetPanel = ensurePanel(for: activeSession, settings: settings, theme: theme)
        applyWindowLevel()
        let screen = Self.activeScreen()
        let finalFrame = Self.targetFrame(for: settings.presentationStyle, on: screen)

        if settings.presentationStyle == .dropDown {
            let startFrame = NSRect(
                x: finalFrame.origin.x,
                y: finalFrame.origin.y + 28,
                width: finalFrame.width,
                height: finalFrame.height
            )
            targetPanel.setFrame(startFrame, display: false)
            targetPanel.alphaValue = 0
        } else {
            targetPanel.setFrame(finalFrame, display: false)
            targetPanel.alphaValue = 0
        }

        isVisible = true
        NSApp.activate(ignoringOtherApps: true)
        targetPanel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            targetPanel.animator().alphaValue = 1
            if settings.presentationStyle == .dropDown {
                targetPanel.animator().setFrame(finalFrame, display: true)
            }
        }

        if isFreshSession {
            activeSession.startIfNeeded()
        }
        activeSession.focusTerminal()
    }

    func hide(allowAutoDestroy: Bool = true) {
        guard let panel, isVisible else { return }
        isVisible = false

        let style = currentSettings.presentationStyle
        let currentFrame = panel.frame
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            if style == .dropDown {
                let dismissedFrame = NSRect(
                    x: currentFrame.origin.x,
                    y: currentFrame.origin.y + 24,
                    width: currentFrame.width,
                    height: currentFrame.height
                )
                panel.animator().setFrame(dismissedFrame, display: true)
            }
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, !self.isVisible else { return }
                self.panel?.orderOut(nil)
                if allowAutoDestroy {
                    self.scheduleAutoDestroyIfNeeded()
                }
            }
        })
    }

    func destroySession() {
        cancelAutoDestroy()
        isVisible = false
        session?.terminateAndCleanup()
        session = nil
        panel?.delegate = nil
        panel?.contentViewController = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }

    func updateSettings(_ settings: QuickTerminalSettings, theme: AppTheme) {
        let styleChanged = currentSettings.presentationStyle != settings.presentationStyle
        let themeChanged = currentTheme != theme
        let fontChanged = currentSettings.fontSize != settings.fontSize
            || currentSettings.fontName != settings.fontName
            || currentSettings.enableLigatures != settings.enableLigatures
        currentSettings = settings
        currentTheme = theme

        guard settings.enabled else {
            destroySession()
            return
        }

        guard let session else { return }
        if fontChanged {
            session.updateFont(
                name: settings.fontName,
                size: settings.fontSize,
                enableLigatures: settings.enableLigatures
            )
        }
        if themeChanged {
            session.applyAppearance(theme: theme, colorScheme: ColorSchemeMode.current)
        }
        if let panel, styleChanged || themeChanged {
            panel.contentViewController = makeHostingController(
                session: session,
                settings: settings,
                theme: theme
            )
            if styleChanged, isVisible {
                let frame = Self.targetFrame(for: settings.presentationStyle, on: Self.activeScreen())
                panel.setFrame(frame, display: true, animate: true)
            }
        }
    }

    func shutdown() {
        destroySession()
    }

    // MARK: - Private

    private func scheduleAutoDestroyIfNeeded() {
        cancelAutoDestroy()
        guard let session, !session.isPinned else { return }
        let delay = currentSettings.autoDestroyDelay
        if delay == .immediate {
            destroySession()
            return
        }
        autoDestroyTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay.seconds))
            guard !Task.isCancelled, let self, !self.isVisible else { return }
            if self.session?.isPinned != true {
                self.destroySession()
            }
        }
    }

    private func cancelAutoDestroy() {
        autoDestroyTask?.cancel()
        autoDestroyTask = nil
    }

    private func ensurePanel(
        for session: QuickTerminalSession,
        settings: QuickTerminalSettings,
        theme: AppTheme
    ) -> QuickTerminalPanel {
        if let existing = panel {
            existing.contentViewController = makeHostingController(
                session: session,
                settings: settings,
                theme: theme
            )
            return existing
        }

        let created = QuickTerminalPanel(
            contentRect: Self.targetFrame(for: settings.presentationStyle, on: Self.activeScreen()),
            styleMask: [.titled, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        created.titleVisibility = .hidden
        created.titlebarAppearsTransparent = true
        created.standardWindowButton(.closeButton)?.isHidden = true
        created.standardWindowButton(.miniaturizeButton)?.isHidden = true
        created.standardWindowButton(.zoomButton)?.isHidden = true
        created.isOpaque = false
        created.backgroundColor = .clear
        created.hasShadow = true
        created.level = .floating
        created.isMovableByWindowBackground = false
        created.hidesOnDeactivate = false
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        created.minSize = NSSize(width: 480, height: 280)
        created.delegate = self
        created.onShortcutAction = { [weak self] action in
            self?.handlePanelShortcut(action)
        }
        created.contentViewController = makeHostingController(
            session: session,
            settings: settings,
            theme: theme
        )
        panel = created
        return created
    }

    private func makeHostingController(
        session: QuickTerminalSession,
        settings: QuickTerminalSettings,
        theme: AppTheme
    ) -> NSHostingController<AnyView> {
        let rootView = QuickTerminalView(
            session: session,
            theme: theme,
            presentationStyle: settings.presentationStyle,
            onTogglePin: { [weak self] in
                self?.togglePin()
            },
            onClear: { [weak session] in
                session?.clearScreen()
            },
            onDestroy: { [weak self] in
                self?.destroySession()
            }
        )
        let controller = NSHostingController(rootView: AnyView(rootView))
        controller.view.wantsLayer = true
        controller.view.layer?.backgroundColor = NSColor.clear.cgColor
        return controller
    }

    private func handlePanelShortcut(_ action: QuickTerminalPanel.ShortcutAction) {
        switch action {
        case .destroy:
            destroySession()
        case .clear:
            session?.clearScreen()
        case .zoomIn:
            session?.adjustFontSize(delta: 1)
        case .zoomOut:
            session?.adjustFontSize(delta: -1)
        case .resetZoom:
            session?.setFontSize(currentSettings.fontSize)
        case .togglePin:
            togglePin()
        }
    }

    private func togglePin() {
        guard let session else { return }
        session.isPinned.toggle()
        applyWindowLevel()
        if session.isPinned {
            cancelAutoDestroy()
        }
    }

    private func applyWindowLevel() {
        panel?.level = (session?.isPinned == true) ? .normal : .floating
    }

    private static func activeScreen() -> NSScreen {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    static func targetFrame(
        for style: QuickTerminalPresentationStyle,
        on screen: NSScreen
    ) -> NSRect {
        let visible = screen.visibleFrame
        switch style {
        case .floating:
            let width = min(max(620, visible.width * 0.56), 840)
            let height = min(max(380, visible.height * 0.52), 540)
            let x = visible.midX - width / 2
            let y = visible.midY - height / 2 + 24
            return NSRect(x: x.rounded(), y: y.rounded(), width: width.rounded(), height: height.rounded())
        case .dropDown:
            let width = min(max(640, visible.width * 0.62), 920)
            let height = min(max(340, visible.height * 0.44), 500)
            let x = visible.midX - width / 2
            let y = visible.maxY - height
            return NSRect(x: x.rounded(), y: y.rounded(), width: width.rounded(), height: height.rounded())
        }
    }
}

extension QuickTerminalService: NSWindowDelegate {
    func windowDidResignKey(_ notification: Notification) {
        guard isVisible, session?.isPinned != true else { return }
        hide(allowAutoDestroy: true)
    }
}

final class QuickTerminalPanel: NSPanel {
    enum ShortcutAction {
        case destroy
        case clear
        case zoomIn
        case zoomOut
        case resetZoom
        case togglePin
    }

    var onShortcutAction: ((ShortcutAction) -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, let chars = event.charactersIgnoringModifiers?.lowercased() {
            switch chars {
            case "w":
                onShortcutAction?(.destroy)
                return true
            case "k":
                onShortcutAction?(.clear)
                return true
            case "=", "+":
                onShortcutAction?(.zoomIn)
                return true
            case "-":
                onShortcutAction?(.zoomOut)
                return true
            case "0":
                onShortcutAction?(.resetZoom)
                return true
            case "p":
                onShortcutAction?(.togglePin)
                return true
            default:
                break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}
