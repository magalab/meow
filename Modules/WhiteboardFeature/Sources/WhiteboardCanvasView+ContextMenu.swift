import AppKit

extension WhiteboardCanvasView {
    override func menu(for event: NSEvent) -> NSMenu? {
        guard isEditing else { return nil }
        let point = scenePoint(forWindowPoint: event.locationInWindow)
        if let hit = hitElement(at: point) {
            if !session.selectedElementIDs.contains(hit.id) {
                session.selectedElementIDs = [hit.id]
                needsDisplay = true
            }
        }
        guard !session.selectedElementIDs.isEmpty else { return nil }

        let menu = NSMenu()
        let isZh = Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") == true

        let frontItem = NSMenuItem(
            title: isZh ? "置于顶层" : "Bring to Front",
            action: #selector(contextBringToFront),
            keyEquivalent: "]"
        )
        frontItem.keyEquivalentModifierMask = [.command]
        frontItem.target = self
        menu.addItem(frontItem)

        let forwardItem = NSMenuItem(
            title: isZh ? "上移一层" : "Bring Forward",
            action: #selector(contextBringForward),
            keyEquivalent: ""
        )
        forwardItem.target = self
        menu.addItem(forwardItem)

        let backwardItem = NSMenuItem(
            title: isZh ? "下移一层" : "Send Backward",
            action: #selector(contextSendBackward),
            keyEquivalent: ""
        )
        backwardItem.target = self
        menu.addItem(backwardItem)

        let backItem = NSMenuItem(
            title: isZh ? "置于底层" : "Send to Back",
            action: #selector(contextSendToBack),
            keyEquivalent: "["
        )
        backItem.keyEquivalentModifierMask = [.command]
        backItem.target = self
        menu.addItem(backItem)

        menu.addItem(.separator())

        let duplicateItem = NSMenuItem(
            title: isZh ? "复制" : "Duplicate",
            action: #selector(contextDuplicateSelection),
            keyEquivalent: "d"
        )
        duplicateItem.keyEquivalentModifierMask = [.command]
        duplicateItem.target = self
        menu.addItem(duplicateItem)

        let deleteItem = NSMenuItem(
            title: isZh ? "删除" : "Delete",
            action: #selector(contextDeleteSelection),
            keyEquivalent: "\u{8}"
        )
        deleteItem.target = self
        menu.addItem(deleteItem)

        return menu
    }

    @objc private func contextBringToFront() {
        session.bringSelectedToFront()
    }

    @objc private func contextBringForward() {
        session.bringSelectedForward()
    }

    @objc private func contextSendBackward() {
        session.sendSelectedBackward()
    }

    @objc private func contextSendToBack() {
        session.sendSelectedToBack()
    }

    @objc private func contextDuplicateSelection() {
        duplicateSelection()
    }

    @objc private func contextDeleteSelection() {
        session.remove(ids: session.selectedElementIDs)
    }
}
