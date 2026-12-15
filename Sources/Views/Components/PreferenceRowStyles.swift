import AppKit
@preconcurrency import ApplicationServices
import Carbon
import SwiftUI

private struct PreferenceGroupEnvironmentKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isInsidePreferenceGroup: Bool {
        get { self[PreferenceGroupEnvironmentKey.self] }
        set { self[PreferenceGroupEnvironmentKey.self] = newValue }
    }
}

struct PreferenceCardGroup<Content: View>: View {
    let theme: AppTheme
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .environment(\.isInsidePreferenceGroup, true)
        .background(palette.surfaceBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(palette.surfaceStroke, lineWidth: 1)
        )
    }
}

struct PreferenceGroupDivider: View {
    var leadingInset: CGFloat = 56

    var body: some View {
        Divider()
            .padding(.leading, leadingInset)
            .padding(.trailing, 14)
    }
}

struct PreferencePanelRowStyle: ViewModifier {
    let palette: ThemePalette
    @Environment(\.isInsidePreferenceGroup) private var isInsideGroup

    func body(content: Content) -> some View {
        if isInsideGroup {
            content
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        } else {
            content
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(palette.surfaceBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.surfaceStroke, lineWidth: 1)
                )
        }
    }
}

extension View {
    func preferencePanelRow(palette: ThemePalette) -> some View {
        modifier(PreferencePanelRowStyle(palette: palette))
    }
}

struct PreferenceIconButtonLabelStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(width: 30, height: 30)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.primary.opacity(0.10), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
