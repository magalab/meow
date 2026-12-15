import AppKit
import SwiftUI

@MainActor
final class ScratchpadService: NSObject, NSWindowDelegate {
    private let store: ScratchpadStore
    private let editorController = ScratchpadEditorController()
    private var panel: ScratchpadPanel?
    private var currentSettings: ScratchpadSettings = .default
    private var currentTheme: AppTheme = .gingerCat
    private var liveFontSize: Double = ScratchpadSettings.default.fontSize
    private var useMonospacedFont: Bool = ScratchpadSettings.default.useMonospacedFont
    private var isPinned = false
    private var savedFrame: NSRect?
    private var isVisible = false

    init(store: ScratchpadStore = ScratchpadStore()) {
        self.store = store
        super.init()
    }

    func toggle(settings: ScratchpadSettings, theme: AppTheme) {
        currentSettings = settings
        currentTheme = theme
        guard settings.enabled else {
            dismiss(releasePanel: true)
            return
        }

        if isVisible, let panel, panel.isVisible {
            if isPinned, !panel.isKeyWindow {
                NSApp.activate(ignoringOtherApps: true)
                panel.makeKeyAndOrderFront(nil)
                editorController.focus()
            } else {
                dismiss(releasePanel: true)
            }
        } else {
            show(settings: settings, theme: theme)
        }
    }

    func show(settings: ScratchpadSettings, theme: AppTheme) {
        currentSettings = settings
        currentTheme = theme
        liveFontSize = settings.fontSize
        useMonospacedFont = settings.useMonospacedFont
        syncEditorController()
        guard settings.enabled else { return }

        store.reloadFromDisk()

        let targetPanel = ensurePanel()
        applyWindowLevel()
        let frame = savedFrame ?? Self.defaultFrame(on: Self.activeScreen())
        targetPanel.setFrame(frame, display: false)
        targetPanel.alphaValue = 0

        isVisible = true
        NSApp.activate(ignoringOtherApps: true)
        targetPanel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            targetPanel.animator().alphaValue = 1
        }
        editorController.focus()
    }

    func dismiss(releasePanel: Bool) {
        store.flush()
        if let frame = panel?.frame {
            savedFrame = frame
        }
        guard let panel, isVisible else {
            if releasePanel {
                tearDownPanel()
            }
            return
        }
        isVisible = false
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.11
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, !self.isVisible else { return }
                if releasePanel {
                    self.tearDownPanel()
                } else {
                    self.panel?.orderOut(nil)
                }
            }
        })
    }

    func updateSettings(_ settings: ScratchpadSettings, theme: AppTheme) {
        currentSettings = settings
        currentTheme = theme
        liveFontSize = settings.fontSize
        useMonospacedFont = settings.useMonospacedFont
        syncEditorController()
        guard settings.enabled else {
            dismiss(releasePanel: true)
            return
        }
    }

    func shutdown() {
        store.flush()
        isVisible = false
        tearDownPanel()
    }

    // MARK: - Private

    private func tearDownPanel() {
        panel?.delegate = nil
        panel?.contentViewController = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }

    private func ensurePanel() -> ScratchpadPanel {
        if let existing = panel {
            syncEditorController()
            return existing
        }

        let created = ScratchpadPanel(
            contentRect: savedFrame ?? Self.defaultFrame(on: Self.activeScreen()),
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
        created.level = isPinned ? .normal : .floating
        created.isMovableByWindowBackground = false
        created.hidesOnDeactivate = false
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        created.minSize = NSSize(width: 480, height: 320)
        created.delegate = self
        created.onShortcut = { [weak self] shortcut in
            self?.handleShortcut(shortcut)
        }
        syncEditorController()
        let rootView = ScratchpadView(
            store: store,
            editorController: editorController,
            onToggleFont: { [weak self] in
                guard let self else { return }
                self.useMonospacedFont.toggle()
                self.syncEditorController()
            },
            onTogglePin: { [weak self] in
                self?.togglePin()
            },
            onClose: { [weak self] in
                self?.dismiss(releasePanel: true)
            }
        )
        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = []
        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
        created.contentViewController = hosting
        panel = created
        return created
    }

    private func syncEditorController() {
        editorController.theme = currentTheme
        editorController.isPinned = isPinned
        editorController.fontSize = liveFontSize
        editorController.useMonospacedFont = useMonospacedFont
    }

    private func togglePin() {
        isPinned.toggle()
        syncEditorController()
        applyWindowLevel()
    }

    private func applyWindowLevel() {
        panel?.level = isPinned ? .normal : .floating
    }

    private func handleShortcut(_ shortcut: ScratchpadPanel.Shortcut) {
        switch shortcut {
        case .close:
            dismiss(releasePanel: true)
        case .togglePin:
            togglePin()
        case .find:
            editorController.showFindBar()
        case let .selectSlot(index):
            store.selectSlot(index)
            editorController.focus()
        case .zoomIn:
            liveFontSize = min(liveFontSize + 1, 24)
            syncEditorController()
        case .zoomOut:
            liveFontSize = max(liveFontSize - 1, 11)
            syncEditorController()
        case .resetZoom:
            liveFontSize = currentSettings.fontSize
            syncEditorController()
        }
    }

    private static func activeScreen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    private static func defaultFrame(on screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        let width = min(max(720, visible.width * 0.52), 1040)
        let height = min(max(500, visible.height * 0.62), 760)
        let x = visible.midX - width / 2
        let y = visible.midY - height / 2 + 20
        return NSRect(x: x.rounded(), y: y.rounded(), width: width.rounded(), height: height.rounded())
    }

    func windowDidResignKey(_ notification: Notification) {
        store.flush()
        guard isVisible, !isPinned else { return }
        dismiss(releasePanel: true)
    }

    func windowDidMove(_ notification: Notification) {
        if let frame = panel?.frame {
            savedFrame = frame
        }
    }

    func windowDidResize(_ notification: Notification) {
        if let frame = panel?.frame {
            savedFrame = frame
        }
    }
}

private final class ScratchpadPanel: NSPanel {
    enum Shortcut {
        case close
        case togglePin
        case find
        case selectSlot(Int)
        case zoomIn
        case zoomOut
        case resetZoom
    }

    var onShortcut: ((Shortcut) -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, let chars = event.charactersIgnoringModifiers?.lowercased() {
            switch chars {
            case "w":
                onShortcut?(.close)
                return true
            case "p":
                onShortcut?(.togglePin)
                return true
            case "f":
                onShortcut?(.find)
                return true
            case "1", "2", "3", "4", "5":
                if let digit = Int(chars) {
                    onShortcut?(.selectSlot(digit - 1))
                    return true
                }
            case "=", "+":
                onShortcut?(.zoomIn)
                return true
            case "-":
                onShortcut?(.zoomOut)
                return true
            case "0":
                onShortcut?(.resetZoom)
                return true
            default:
                break
            }
        }
        if event.keyCode == 53, flags.isEmpty {
            onShortcut?(.close)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
