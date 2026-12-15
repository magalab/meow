import AppKit
import SwiftTerm
import SwiftUI

struct QuickTerminalView: View {
    @ObservedObject var session: QuickTerminalSession
    @ObservedObject private var lang = LanguageManager.shared
    let theme: AppTheme
    let presentationStyle: QuickTerminalPresentationStyle
    let onTogglePin: () -> Void
    let onClear: () -> Void
    let onDestroy: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredButton: ToolbarButton?

    private enum ToolbarButton {
        case pin
        case clear
        case destroy
    }

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    private var containerShape: UnevenRoundedRectangle {
        switch presentationStyle {
        case .floating:
            return UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 18,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18,
                style: .continuous
            )
        case .dropDown:
            return UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: 16,
                bottomTrailingRadius: 16,
                topTrailingRadius: 0,
                style: .continuous
            )
        }
    }

    private var surfaceColor: SwiftUI.Color {
        SwiftUI.Color(nsColor: QuickTerminalSession.surfaceNSColor(isDark: colorScheme == .dark))
    }

    var body: some View {
        let _ = lang.refreshToken
        ZStack {
            // Unified seamless surface matching SwiftTerm's nativeBackgroundColor (zero frame seam).
            surfaceColor

            VStack(spacing: 0) {
                titleBar
                Divider()
                    .opacity(colorScheme == .dark ? 0.28 : 0.35)

                QuickTerminalHostView(terminalView: session.terminalView)
                    .padding(.leading, 14)
                    .padding(.trailing, 8)
                    .padding(.top, 10)
                    .padding(.bottom, 12)
            }
        }
        .clipShape(containerShape)
        .overlay(
            containerShape
                .stroke(
                    colorScheme == .dark
                        ? Color.white.opacity(0.14)
                        : Color.black.opacity(0.10),
                    lineWidth: 1
                )
        )
        .onChange(of: colorScheme) { _, newScheme in
            session.applyAppearance(
                theme: theme,
                colorScheme: newScheme == .dark ? .dark : .light
            )
        }
    }

    private var titleBar: some View {
        ZStack {
            if presentationStyle == .floating {
                QuickTerminalDragArea()
            }

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "terminal")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.preferencesAccent)

                    Text(session.displayDirectoryName)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06))
                )

                HStack(spacing: 4) {
                    Image(systemName: session.isPinned ? "pin.fill" : "flame")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(session.isPinned ? L10n.quickTerminalPinnedBadge : L10n.quickTerminalEphemeralBadge)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(session.isPinned ? palette.preferencesAccent : .secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(
                            session.isPinned
                                ? palette.iconChipBackground
                                : Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.04)
                        )
                )

                Spacer(minLength: 8)

                toolbarButton(
                    id: .pin,
                    symbol: session.isPinned ? "pin.fill" : "pin",
                    isActive: session.isPinned,
                    help: session.isPinned ? L10n.quickTerminalUnpinHelp : L10n.quickTerminalPinHelp
                ) {
                    withAnimation(.snappy(duration: 0.18)) {
                        onTogglePin()
                    }
                }

                toolbarButton(
                    id: .clear,
                    symbol: "eraser",
                    isActive: false,
                    help: L10n.quickTerminalClearHelp,
                    action: onClear
                )

                toolbarButton(
                    id: .destroy,
                    symbol: "xmark",
                    isActive: false,
                    isDestructive: true,
                    help: L10n.quickTerminalDestroyHelp,
                    action: onDestroy
                )
            }
            .padding(.horizontal, 12)
        }
        .frame(height: 36)
    }

    private func toolbarButton(
        id: ToolbarButton,
        symbol: String,
        isActive: Bool,
        isDestructive: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredButton == id
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(
                    isDestructive && isHovered
                        ? Color.red
                        : (isActive ? palette.preferencesAccent : .secondary)
                )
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
}

private struct QuickTerminalHostView: NSViewRepresentable {
    let terminalView: LocalProcessTerminalView

    func makeNSView(context: Context) -> LocalProcessTerminalView {
        terminalView
    }

    func updateNSView(_ nsView: LocalProcessTerminalView, context: Context) {}
}

private struct QuickTerminalDragArea: NSViewRepresentable {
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
