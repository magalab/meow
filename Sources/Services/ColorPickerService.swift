import AppKit
import SwiftUI

@MainActor
final class ColorPickerService: NSObject, NSWindowDelegate {
    private let historyStore: SampledColorHistoryStore
    private var panel: ColorPickerPanel?

    init(historyStore: SampledColorHistoryStore = SampledColorHistoryStore()) {
        self.historyStore = historyStore
        super.init()
    }

    func pickColor(theme: AppTheme) {
        dismiss()

        let sampler = NSColorSampler()
        sampler.show { [weak self] selectedColor in
            Task { @MainActor [weak self] in
                guard let self,
                      let selectedColor,
                      let sampled = SampledColor(nsColor: selectedColor)
                else { return }

                let recent = self.historyStore.record(sampled)
                self.copyToPasteboard(sampled.hexString)
                self.presentResult(sampled, recentColors: recent, theme: theme)
            }
        }
    }

    func dismiss() {
        panel?.delegate = nil
        panel?.contentViewController = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }

    private func presentResult(
        _ color: SampledColor,
        recentColors: [SampledColor],
        theme: AppTheme
    ) {
        dismiss()

        let rootView = ColorPickerResultView(
            initialColor: color,
            recentColors: recentColors,
            theme: theme,
            onCopy: { [weak self] value in
                self?.copyToPasteboard(value)
            },
            onPickAgain: { [weak self] in
                self?.pickColor(theme: theme)
            },
            onClose: { [weak self] in
                self?.dismiss()
            }
        )
        let hosting = NSHostingController(rootView: rootView)
        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
        let fitted = hosting.view.fittingSize
        let size = NSSize(
            width: max(316, fitted.width),
            height: max(210, fitted.height)
        )

        let origin = Self.panelOrigin(near: NSEvent.mouseLocation, size: size)
        let created = ColorPickerPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        created.isOpaque = false
        created.backgroundColor = .clear
        created.hasShadow = true
        created.level = .floating
        created.isMovableByWindowBackground = true
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        created.delegate = self
        created.onEscape = { [weak self] in
            self?.dismiss()
        }
        created.contentViewController = hosting
        created.alphaValue = 0

        panel = created
        NSApp.activate(ignoringOtherApps: true)
        created.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            created.animator().alphaValue = 1
        }
    }

    private func copyToPasteboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private static func panelOrigin(near point: NSPoint, size: NSSize) -> NSPoint {
        let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        let margin: CGFloat = 14
        let rawX = point.x + 18
        let rawY = point.y - size.height - 18
        let x = min(max(rawX, visible.minX + margin), visible.maxX - size.width - margin)
        let y = min(max(rawY, visible.minY + margin), visible.maxY - size.height - margin)
        return NSPoint(x: x.rounded(), y: y.rounded())
    }

    func windowDidResignKey(_ notification: Notification) {
        dismiss()
    }
}

private final class ColorPickerPanel: NSPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onEscape?()
            return
        }
        super.keyDown(with: event)
    }
}
