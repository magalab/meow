import SwiftUI

struct QuickTerminalPreferencesView: View {
    let theme: AppTheme
    let hotkeyRegistrationError: String?
    @Binding var settings: QuickTerminalSettings
    @Environment(\.colorScheme) private var colorScheme
    @State private var installedFonts: [String] = []

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    var body: some View {
        VStack(spacing: 12) {
            PreferenceToggleRow(
                title: L10n.quickTerminalEnabledTitle,
                subtitle: L10n.quickTerminalEnabledSubtitle,
                symbol: "terminal",
                theme: theme,
                isOn: $settings.enabled
            )

            if settings.enabled {
                PreferenceCardGroup(theme: theme) {
                    PreferenceHotkeyRecorderRow(
                        title: L10n.quickTerminalHotkeyTitle,
                        subtitle: L10n.quickTerminalHotkeySubtitle,
                        symbol: "keyboard",
                        theme: theme,
                        keyCode: settings.hotkeyKeyCode,
                        modifiers: settings.hotkeyModifiers
                    ) { keyCode, modifiers in
                        settings.hotkeyKeyCode = keyCode
                        settings.hotkeyModifiers = modifiers
                    }

                    PreferenceGroupDivider()

                    pickerRow(
                        title: L10n.quickTerminalStyleTitle,
                        subtitle: L10n.quickTerminalStyleSubtitle,
                        symbol: "macwindow.on.rectangle",
                        selection: $settings.presentationStyle,
                        options: QuickTerminalPresentationStyle.allCases
                    ) { style in
                        switch style {
                        case .floating: return L10n.quickTerminalStyleFloating
                        case .dropDown: return L10n.quickTerminalStyleDropDown
                        }
                    }

                    PreferenceGroupDivider()

                    pickerRow(
                        title: L10n.quickTerminalDelayTitle,
                        subtitle: L10n.quickTerminalDelaySubtitle,
                        symbol: "flame",
                        selection: $settings.autoDestroyDelay,
                        options: QuickTerminalAutoDestroyDelay.allCases
                    ) { delay in
                        switch delay {
                        case .immediate: return L10n.quickTerminalDelayImmediate
                        case .thirtySeconds: return L10n.quickTerminalDelay30s
                        case .oneMinute: return L10n.quickTerminalDelay1m
                        case .fiveMinutes: return L10n.quickTerminalDelay5m
                        }
                    }

                    PreferenceGroupDivider()

                    fontPickerRow

                    PreferenceGroupDivider()

                    fontSizeRow

                    PreferenceGroupDivider()

                    PreferenceToggleRow(
                        title: L10n.quickTerminalLigaturesTitle,
                        subtitle: L10n.quickTerminalLigaturesSubtitle,
                        symbol: "textformat.abc",
                        theme: theme,
                        isOn: $settings.enableLigatures
                    )

                    PreferenceGroupDivider()

                    PreferenceToggleRow(
                        title: L10n.quickTerminalFinderTitle,
                        subtitle: L10n.quickTerminalFinderSubtitle,
                        symbol: "folder",
                        theme: theme,
                        isOn: $settings.followFinderDirectory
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
        .onAppear {
            if installedFonts.isEmpty {
                installedFonts = QuickTerminalSession.availableMonospacedFontFamilies()
            }
        }
    }

    private var fontOptions: [String] {
        var options = [""]
        if !settings.fontName.isEmpty, !installedFonts.contains(settings.fontName) {
            options.append(settings.fontName)
        }
        options.append(contentsOf: installedFonts)
        return options
    }

    private var fontPickerRow: some View {
        pickerRow(
            title: L10n.quickTerminalFontTitle,
            subtitle: L10n.quickTerminalFontSubtitle,
            symbol: "textformat",
            selection: $settings.fontName,
            options: fontOptions
        ) { name in
            name.isEmpty ? L10n.quickTerminalFontSystemDefault : name
        }
    }

    private var fontSizeRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "textformat.size")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.preferencesAccent)
                .frame(width: 30, height: 30)
                .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.quickTerminalFontSizeTitle)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text(L10n.quickTerminalFontSizeSubtitle)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Slider(value: $settings.fontSize, in: 11...20, step: 1)
                .frame(width: 140)
            Text("\(Int(settings.fontSize)) pt")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
        .preferencePanelRow(palette: palette)
    }

    private func pickerRow<Value: Hashable>(
        title: String,
        subtitle: String,
        symbol: String,
        selection: Binding<Value>,
        options: [Value],
        label: @escaping (Value) -> String
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.preferencesAccent)
                .frame(width: 30, height: 30)
                .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("", selection: selection) {
                ForEach(options, id: \.self) { option in
                    Text(label(option)).tag(option)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(width: 150)
        }
        .preferencePanelRow(palette: palette)
    }
}
