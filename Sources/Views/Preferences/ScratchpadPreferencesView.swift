import SwiftUI

struct ScratchpadPreferencesView: View {
    let theme: AppTheme
    let hotkeyRegistrationError: String?
    @Binding var settings: ScratchpadSettings
    @Environment(\.colorScheme) private var colorScheme

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    var body: some View {
        VStack(spacing: 12) {
            PreferenceToggleRow(
                title: L10n.scratchpadEnabledTitle,
                subtitle: L10n.scratchpadEnabledSubtitle,
                symbol: "note.text",
                theme: theme,
                isOn: $settings.enabled
            )

            if settings.enabled {
                PreferenceCardGroup(theme: theme) {
                    PreferenceHotkeyRecorderRow(
                        title: L10n.scratchpadHotkeyTitle,
                        subtitle: L10n.scratchpadHotkeySubtitle,
                        symbol: "keyboard",
                        theme: theme,
                        keyCode: settings.hotkeyKeyCode,
                        modifiers: settings.hotkeyModifiers
                    ) { keyCode, modifiers in
                        settings.hotkeyKeyCode = keyCode
                        settings.hotkeyModifiers = modifiers
                    }

                    PreferenceGroupDivider()

                    fontSizeRow

                    PreferenceGroupDivider()

                    PreferenceToggleRow(
                        title: L10n.scratchpadMonoTitle,
                        subtitle: L10n.scratchpadMonoSubtitle,
                        symbol: "chevron.left.forwardslash.chevron.right",
                        theme: theme,
                        isOn: $settings.useMonospacedFont
                    )
                }

                if let hotkeyRegistrationError {
                    Label(hotkeyRegistrationError, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                }
            }
        }
        .animation(.snappy(duration: 0.22), value: settings.enabled)
    }

    private var fontSizeRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "textformat.size")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.preferencesAccent)
                .frame(width: 30, height: 30)
                .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.scratchpadFontSizeTitle)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text(L10n.scratchpadFontSizeSubtitle)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Slider(value: $settings.fontSize, in: 11...22, step: 0.5)
                .frame(width: 140)
            Text(String(format: "%.1f pt", settings.fontSize))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 50, alignment: .trailing)
        }
        .preferencePanelRow(palette: palette)
    }
}
