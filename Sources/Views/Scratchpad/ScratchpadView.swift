import AppKit
import SwiftUI

struct ScratchpadView: View {
    @ObservedObject var store: ScratchpadStore
    @ObservedObject var editorController: ScratchpadEditorController
    @ObservedObject private var lang = LanguageManager.shared
    let onToggleFont: () -> Void
    let onTogglePin: () -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var statusBanner: String?
    @State private var hoveredButton: ToolbarAction?

    private enum ToolbarAction {
        case formatJSON
        case copyAll
        case toggleFont
        case clear
        case pin
        case close
    }

    private var palette: ThemePalette {
        MeowTheme.palette(theme: editorController.theme, scheme: colorScheme)
    }

    private var surfaceColor: Color {
        colorScheme == .dark
            ? Color(red: 0.11, green: 0.116, blue: 0.138)
            : Color(red: 0.982, green: 0.980, blue: 0.974)
    }

    private var lineCount: Int {
        let text = store.currentText
        guard !text.isEmpty else { return 0 }
        return text.components(separatedBy: .newlines).count
    }

    private var charCount: Int {
        store.currentText.count
    }

    private var canFormatJSON: Bool {
        store.prettifiedJSONIfValid() != nil
    }

    var body: some View {
        let _ = lang.refreshToken
        ZStack {
            surfaceColor

            VStack(spacing: 0) {
                titleBar
                Divider()
                    .opacity(colorScheme == .dark ? 0.28 : 0.35)

                ScratchpadTextView(
                    text: store.currentText,
                    slotIndex: store.selectedSlot,
                    fontSize: editorController.fontSize,
                    useMonospacedFont: editorController.useMonospacedFont,
                    accentColor: NSColor(palette.preferencesAccent),
                    isDark: colorScheme == .dark,
                    controller: editorController,
                    onTextChange: { newText in
                        store.updateCurrentText(newText)
                    }
                )

                Divider()
                    .opacity(colorScheme == .dark ? 0.22 : 0.28)
                footerBar
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    colorScheme == .dark
                        ? Color.white.opacity(0.14)
                        : Color.black.opacity(0.10),
                    lineWidth: 1
                )
        )
        .onChange(of: store.selectedSlot) { _, _ in
            editorController.resetSelectionCount()
        }
    }

    private var titleBar: some View {
        ZStack {
            ScratchpadDragArea()

            HStack(spacing: 6) {
                slotSelector

                Spacer(minLength: 8)

                if canFormatJSON {
                    toolbarButton(
                        id: .formatJSON,
                        symbol: "curlybraces",
                        isActive: true,
                        help: L10n.scratchpadFormatJSONHelp
                    ) {
                        if let pretty = store.prettifiedJSONIfValid() {
                            editorController.replaceAllUndoable(with: pretty)
                            store.updateCurrentText(pretty)
                            showBanner(L10n.scratchpadJSONFormatted)
                        }
                    }
                }

                toolbarButton(
                    id: .copyAll,
                    symbol: "doc.on.doc",
                    isActive: false,
                    help: L10n.scratchpadCopyAllHelp
                ) {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.setString(store.currentText, forType: .string)
                    showBanner(L10n.scratchpadCopied)
                }

                toolbarButton(
                    id: .toggleFont,
                    symbol: "chevron.left.forwardslash.chevron.right",
                    isActive: editorController.useMonospacedFont,
                    help: L10n.scratchpadFontToggleHelp,
                    action: onToggleFont
                )

                toolbarButton(
                    id: .clear,
                    symbol: "eraser",
                    isActive: false,
                    help: L10n.scratchpadClearHelp
                ) {
                    guard !store.currentText.isEmpty else { return }
                    editorController.replaceAllUndoable(with: "")
                    store.updateCurrentText("")
                }

                toolbarButton(
                    id: .pin,
                    symbol: editorController.isPinned ? "pin.fill" : "pin",
                    isActive: editorController.isPinned,
                    help: editorController.isPinned ? L10n.scratchpadUnpinHelp : L10n.scratchpadPinHelp,
                    action: onTogglePin
                )

                toolbarButton(
                    id: .close,
                    symbol: "xmark",
                    isActive: false,
                    help: L10n.scratchpadCloseHelp,
                    action: onClose
                )
            }
            .padding(.horizontal, 12)
        }
        .frame(height: 38)
    }

    private var slotSelector: some View {
        HStack(spacing: 4) {
            ForEach(0..<ScratchpadSnapshot.slotCount, id: \.self) { index in
                let isSelected = store.selectedSlot == index
                let hasText = store.hasContent(in: index)
                Button {
                    withAnimation(.snappy(duration: 0.16)) {
                        store.selectSlot(index)
                    }
                    editorController.focus()
                } label: {
                    HStack(spacing: 3.5) {
                        Circle()
                            .fill(
                                isSelected
                                    ? palette.preferencesAccent
                                    : (hasText ? Color.primary.opacity(0.45) : Color.primary.opacity(0.16))
                            )
                            .frame(width: 6, height: 6)
                        Text("\(index + 1)")
                            .font(.system(size: 11, weight: isSelected ? .bold : .medium, design: .rounded))
                            .foregroundStyle(isSelected ? palette.preferencesAccent : .secondary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(
                                isSelected
                                    ? palette.iconChipBackground
                                    : Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.04)
                            )
                    )
                    .overlay(
                        Capsule()
                            .stroke(
                                isSelected ? palette.preferencesAccent.opacity(0.32) : Color.clear,
                                lineWidth: 0.8
                            )
                    )
                }
                .buttonStyle(.plain)
                .help(String(format: L10n.scratchpadSlotHelp, index + 1, index + 1))
            }
        }
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            Text(String(format: L10n.scratchpadStatusLines, lineCount, charCount))
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)

            if editorController.selectedCharacterCount > 0 {
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(String(format: L10n.scratchpadStatusSelected, editorController.selectedCharacterCount))
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.preferencesAccent)
            }

            Spacer()

            if let statusBanner {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                    Text(statusBanner)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(palette.preferencesAccent)
                .transition(.opacity)
            } else {
                Text(L10n.scratchpadStatusAutosaved)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 26)
    }

    private func toolbarButton(
        id: ToolbarAction,
        symbol: String,
        isActive: Bool,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredButton == id
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isActive ? palette.preferencesAccent : .secondary)
                .frame(width: 26, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            isHovered
                                ? Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08)
                                : (isActive ? palette.iconChipBackground : Color.clear)
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredButton = hovering ? id : (hoveredButton == id ? nil : hoveredButton)
        }
        .help(help)
    }

    private func showBanner(_ text: String) {
        withAnimation(.snappy(duration: 0.16)) {
            statusBanner = text
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if statusBanner == text {
                withAnimation(.snappy(duration: 0.16)) {
                    statusBanner = nil
                }
            }
        }
    }
}

private struct ScratchpadDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragNSView {
        DragNSView()
    }

    func updateNSView(_ nsView: DragNSView, context: Context) {}

    final class DragNSView: NSView {
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                window?.zoom(nil)
            } else {
                window?.performDrag(with: event)
            }
        }
    }
}
