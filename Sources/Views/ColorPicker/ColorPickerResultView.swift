import AppKit
import SwiftUI

struct ColorPickerResultView: View {
    @ObservedObject private var lang = LanguageManager.shared
    @State private var selectedColor: SampledColor
    let recentColors: [SampledColor]
    let theme: AppTheme
    let onCopy: (String) -> Void
    let onPickAgain: () -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var copiedFormat: ColorCopyFormat? = .hex
    @State private var hoveredFormat: ColorCopyFormat?

    init(
        initialColor: SampledColor,
        recentColors: [SampledColor],
        theme: AppTheme,
        onCopy: @escaping (String) -> Void,
        onPickAgain: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self._selectedColor = State(initialValue: initialColor)
        self.recentColors = recentColors
        self.theme = theme
        self.onCopy = onCopy
        self.onPickAgain = onPickAgain
        self.onClose = onClose
    }

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    var body: some View {
        let _ = lang.refreshToken
        ZStack {
            NativeVisualEffectView(
                material: .popover,
                blendingMode: .behindWindow,
                state: .active
            )

            VStack(alignment: .leading, spacing: 12) {
                headerRow
                formatsCard
                if recentColors.count > 1 {
                    recentSwatchesRow
                }
            }
            .padding(14)
        }
        .frame(width: 316)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    colorScheme == .dark
                        ? Color.white.opacity(0.14)
                        : Color.black.opacity(0.09),
                    lineWidth: 1
                )
        )
    }

    private var headerRow: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(selectedColor.swiftUIColor)
                .frame(width: 42, height: 42)
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.primary.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.12), radius: 4, y: 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(selectedColor.hexString)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundStyle(.primary)

                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.preferencesAccent)
                    Text(
                        copiedFormat.map {
                            String(format: L10n.colorPickerCopiedFormat, $0.label)
                        } ?? L10n.colorPickerCopied
                    )
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)

            Button(action: onPickAgain) {
                Image(systemName: "eyedropper")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.preferencesAccent)
                    .frame(width: 28, height: 28)
                    .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(L10n.colorPickerPickAgain)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(L10n.actionCancel)
        }
    }

    private var formatsCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(ColorCopyFormat.allCases.enumerated()), id: \.element.id) { index, format in
                let value = selectedColor.formatted(as: format)
                let isCopied = copiedFormat == format
                let isHovered = hoveredFormat == format

                Button {
                    copy(value, format: format)
                } label: {
                    HStack(spacing: 8) {
                        Text(format.label)
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .frame(width: 46, alignment: .leading)

                        Text(value)
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Spacer(minLength: 4)

                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(isCopied ? palette.preferencesAccent : .secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        isHovered
                            ? Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05)
                            : Color.clear
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    hoveredFormat = hovering ? format : (hoveredFormat == format ? nil : hoveredFormat)
                }

                if index < ColorCopyFormat.allCases.count - 1 {
                    Divider()
                        .padding(.horizontal, 10)
                        .opacity(0.55)
                }
            }
        }
        .background(palette.surfaceBackground, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(palette.surfaceStroke, lineWidth: 1)
        )
    }

    private var recentSwatchesRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.colorPickerRecentTitle)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)

            HStack(spacing: 7) {
                ForEach(recentColors.prefix(10)) { color in
                    let isSelected = color.hexString == selectedColor.hexString
                    Button {
                        selectedColor = color
                        copy(color.hexString, format: .hex)
                    } label: {
                        Circle()
                            .fill(color.swiftUIColor)
                            .frame(width: 20, height: 20)
                            .overlay(
                                Circle()
                                    .stroke(
                                        isSelected
                                            ? palette.preferencesAccent
                                            : Color.primary.opacity(0.16),
                                        lineWidth: isSelected ? 2 : 1
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .help(color.hexString)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func copy(_ value: String, format: ColorCopyFormat) {
        onCopy(value)
        withAnimation(.snappy(duration: 0.16)) {
            copiedFormat = format
        }
    }
}
