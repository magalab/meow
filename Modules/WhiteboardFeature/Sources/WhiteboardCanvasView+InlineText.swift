import AppKit

enum InlineTextTarget {
    case newText(scenePoint: CGPoint)
    case existingElement(WhiteboardElement)
}

@MainActor
final class InlineTextEditorState {
    let textField: NSTextField
    let target: InlineTextTarget
    var isFinished = false

    var editingElementID: UUID? {
        if case let .existingElement(element) = target {
            return element.id
        }
        return nil
    }

    init(textField: NSTextField, target: InlineTextTarget) {
        self.textField = textField
        self.target = target
    }
}

extension WhiteboardCanvasView: NSTextFieldDelegate {
    func viewPoint(forScenePoint point: CGPoint) -> CGPoint {
        let camera = session.document.camera
        return CGPoint(
            x: point.x * camera.zoom + camera.offset.x,
            y: point.y * camera.zoom + camera.offset.y
        )
    }

    func promptForText(at point: CGPoint) {
        beginInlineTextEditing(
            target: .newText(scenePoint: point),
            initialText: "",
            style: session.currentStyle,
            centered: false
        )
    }

    func promptForText(element: WhiteboardElement) {
        beginInlineTextEditing(
            target: .existingElement(element),
            initialText: element.text ?? "",
            style: element.style,
            centered: element.kind != .text
        )
    }

    func beginInlineTextEditing(
        target: InlineTextTarget,
        initialText: String,
        style: WhiteboardElementStyle,
        centered: Bool
    ) {
        commitInlineTextEditor()

        let camera = session.document.camera
        let fontSize = max(12, min(72, CGFloat(style.fontSize * camera.zoom)))
        let fieldHeight = max(30, fontSize * 1.65)
        let fieldFrame: CGRect
        switch target {
        case let .newText(scenePoint):
            let origin = viewPoint(forScenePoint: scenePoint)
            let width: CGFloat = 220
            fieldFrame = CGRect(
                x: min(max(12, origin.x), max(12, bounds.width - width - 12)),
                y: min(max(12, origin.y - fieldHeight / 2), max(12, bounds.height - fieldHeight - 12)),
                width: width,
                height: fieldHeight
            )
        case let .existingElement(element):
            let frame = element.frame
            let topLeft = viewPoint(forScenePoint: frame.origin)
            let scaledWidth = CGFloat(frame.width * camera.zoom)
            let scaledHeight = CGFloat(frame.height * camera.zoom)
            if element.kind == .text {
                let width = max(180, scaledWidth + 40)
                fieldFrame = CGRect(
                    x: min(max(12, topLeft.x - 4), max(12, bounds.width - width - 12)),
                    y: min(max(12, topLeft.y - 4), max(12, bounds.height - fieldHeight - 12)),
                    width: width,
                    height: max(fieldHeight, scaledHeight + 8)
                )
            } else {
                let width = max(140, scaledWidth - 16)
                let centerX = topLeft.x + scaledWidth / 2
                let centerY = topLeft.y + scaledHeight / 2
                fieldFrame = CGRect(
                    x: min(max(12, centerX - width / 2), max(12, bounds.width - width - 12)),
                    y: min(max(12, centerY - fieldHeight / 2), max(12, bounds.height - fieldHeight - 12)),
                    width: width,
                    height: fieldHeight
                )
            }
        }

        let textColor = NSColor(whiteboardHex: style.strokeHex)
        let rgb = textColor.usingColorSpace(.sRGB) ?? textColor
        let luminance = 0.299 * rgb.redComponent + 0.587 * rgb.greenComponent + 0.114 * rgb.blueComponent
        let fieldBackground = luminance > 0.65
            ? NSColor(white: 0.14, alpha: 0.94)
            : NSColor(white: 0.98, alpha: 0.95)

        let field = NSTextField(frame: fieldFrame)
        field.stringValue = initialText
        field.placeholderString = WhiteboardLocalization.text("whiteboard.text.placeholder")
        field.font = NSFont.systemFont(ofSize: fontSize, weight: centered ? .medium : .regular)
        field.alignment = centered ? .center : .left
        field.textColor = textColor
        field.isEditable = true
        field.isSelectable = true
        field.isBezeled = false
        field.drawsBackground = true
        field.backgroundColor = fieldBackground
        field.focusRingType = .none
        field.wantsLayer = true
        field.layer?.cornerRadius = 7
        field.layer?.borderWidth = 1.5
        field.layer?.borderColor = NSColor.controlAccentColor.cgColor
        field.delegate = self

        addSubview(field)
        inlineTextEditor = InlineTextEditorState(textField: field, target: target)
        needsDisplay = true
        DispatchQueue.main.async { [weak self, weak field] in
            guard let self, let field, self.inlineTextEditor?.textField === field else { return }
            self.window?.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
        }
    }

    func commitInlineTextEditor() {
        guard let editor = inlineTextEditor, !editor.isFinished else { return }
        editor.isFinished = true
        inlineTextEditor = nil
        let rawText = editor.textField.stringValue
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        editor.textField.delegate = nil
        editor.textField.removeFromSuperview()
        window?.makeFirstResponder(self)

        switch editor.target {
        case let .newText(scenePoint):
            guard !text.isEmpty else {
                needsDisplay = true
                return
            }
            let width = max(80, Double(text.count) * session.currentStyle.fontSize * 0.65)
            session.add(WhiteboardElement(
                kind: .text,
                origin: WhiteboardPoint(scenePoint),
                size: WhiteboardSize(width: width, height: session.currentStyle.fontSize * 1.5),
                text: text,
                style: session.currentStyle
            ))
        case let .existingElement(element):
            if element.kind == .text {
                if !text.isEmpty {
                    session.updateText(
                        id: element.id,
                        text: text,
                        size: WhiteboardSize(
                            width: max(80, Double(text.count) * element.style.fontSize * 0.65),
                            height: element.style.fontSize * 1.5
                        )
                    )
                }
            } else {
                session.updateShapeLabel(id: element.id, text: text)
            }
        }
        needsDisplay = true
    }

    func cancelInlineTextEditor() {
        guard let editor = inlineTextEditor, !editor.isFinished else { return }
        editor.isFinished = true
        inlineTextEditor = nil
        editor.textField.delegate = nil
        editor.textField.removeFromSuperview()
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            commitInlineTextEditor()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            cancelInlineTextEditor()
            return true
        }
        return false
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        commitInlineTextEditor()
    }
}
