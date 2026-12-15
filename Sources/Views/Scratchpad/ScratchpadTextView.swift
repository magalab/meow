import AppKit
import SwiftUI

@MainActor
final class ScratchpadEditorController: ObservableObject {
    @Published var theme: AppTheme = .gingerCat
    @Published var isPinned: Bool = false
    @Published var fontSize: Double = ScratchpadSettings.default.fontSize
    @Published var useMonospacedFont: Bool = ScratchpadSettings.default.useMonospacedFont
    @Published private(set) var selectedCharacterCount: Int = 0

    weak var textView: NSTextView?

    func syncSelectionCount() {
        let count = textView?.selectedRange().length ?? 0
        if selectedCharacterCount != count {
            selectedCharacterCount = count
        }
    }

    func resetSelectionCount() {
        if selectedCharacterCount != 0 {
            selectedCharacterCount = 0
        }
    }

    func replaceAllUndoable(with newText: String) {
        guard let textView else { return }
        let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
        guard textView.shouldChangeText(in: fullRange, replacementString: newText) else { return }
        textView.replaceCharacters(in: fullRange, with: newText)
        textView.didChangeText()
    }

    func focus() {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
    }

    func showFindBar() {
        guard let textView else { return }
        let item = NSMenuItem()
        item.tag = NSTextFinder.Action.showFindInterface.rawValue
        textView.performFindPanelAction(item)
    }
}

struct ScratchpadTextView: NSViewRepresentable {
    let text: String
    let slotIndex: Int
    let fontSize: Double
    let useMonospacedFont: Bool
    let accentColor: NSColor
    let isDark: Bool
    let controller: ScratchpadEditorController
    let onTextChange: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsetsZero

        let textView = PlainPasteTextView()
        textView.delegate = context.coordinator
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 14, height: 12)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )

        applyStyling(to: textView)
        textView.string = text

        scrollView.documentView = textView
        controller.textView = textView
        context.coordinator.lastSlotIndex = slotIndex
        context.coordinator.lastStyleSignature = styleSignature
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }
        controller.textView = textView
        if context.coordinator.lastStyleSignature != styleSignature {
            context.coordinator.lastStyleSignature = styleSignature
            applyStyling(to: textView)
        }

        if context.coordinator.lastSlotIndex != slotIndex {
            context.coordinator.lastSlotIndex = slotIndex
            context.coordinator.isProgrammaticUpdate = true
            textView.string = text
            textView.undoManager?.removeAllActions()
            textView.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
            context.coordinator.isProgrammaticUpdate = false
        } else if textView.string != text {
            context.coordinator.isProgrammaticUpdate = true
            let selected = textView.selectedRange()
            textView.string = text
            let maxLen = (text as NSString).length
            let clampedLoc = min(selected.location, maxLen)
            textView.setSelectedRange(NSRange(location: clampedLoc, length: 0))
            context.coordinator.isProgrammaticUpdate = false
        }
    }

    private var styleSignature: String {
        "\(fontSize)|\(useMonospacedFont)|\(isDark)|\(accentColor.description)"
    }

    private func applyStyling(to textView: NSTextView) {
        let font: NSFont = useMonospacedFont
            ? NSFont.monospacedSystemFont(ofSize: CGFloat(fontSize), weight: .regular)
            : NSFont.systemFont(ofSize: CGFloat(fontSize), weight: .regular)
        let foreground = isDark
            ? NSColor(srgbRed: 0.92, green: 0.93, blue: 0.95, alpha: 1)
            : NSColor(srgbRed: 0.13, green: 0.14, blue: 0.17, alpha: 1)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 1.24

        textView.font = font
        textView.textColor = foreground
        textView.insertionPointColor = accentColor
        textView.selectedTextAttributes = [
            .backgroundColor: NSColor.selectedTextBackgroundColor,
            .foregroundColor: NSColor.selectedTextColor,
        ]
        textView.typingAttributes = [
            .font: font,
            .foregroundColor: foreground,
            .paragraphStyle: paragraph,
        ]
        if let storage = textView.textStorage, storage.length > 0 {
            let full = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.addAttributes([
                .font: font,
                .foregroundColor: foreground,
                .paragraphStyle: paragraph,
            ], range: full)
            storage.endEditing()
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ScratchpadTextView
        var lastSlotIndex: Int = 0
        var lastStyleSignature: String = ""
        var isProgrammaticUpdate = false

        init(parent: ScratchpadTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isProgrammaticUpdate,
                  let textView = notification.object as? NSTextView
            else { return }
            parent.onTextChange(textView.string)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isProgrammaticUpdate else { return }
            let controller = parent.controller
            Task { @MainActor in
                controller.syncSelectionCount()
            }
        }
    }
}

private final class PlainPasteTextView: NSTextView {
    override func paste(_ sender: Any?) {
        pasteAsPlainText(sender)
    }
}
