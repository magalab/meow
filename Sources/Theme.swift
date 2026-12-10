import SwiftUI

struct ThemePalette {
    let launcherAccent: Color
    let preferencesAccent: Color
    let danger: Color
    let launcherGradient: [Color]
    let preferencesGradient: [Color]
    let glassTintGradient: [Color]
    let glassStroke: Color
    let surfaceBackground: Color
    let surfaceStroke: Color
    let iconChipBackground: Color
    let filterCapsuleBackground: Color
    let selectionBackground: Color
    let selectionStroke: Color
    let preferencesPanelBackground: Color
    let preferencesPanelStroke: Color
}

enum MeowTheme {
    static func palette(theme: AppTheme, scheme: ColorScheme) -> ThemePalette {
        switch theme {
        case .gingerCat:
            return gingerCatPalette(for: scheme)
        case .mistBlue:
            return mistBluePalette(for: scheme)
        case .graphiteAmber:
            return graphiteAmberPalette(for: scheme)
        case .mossInk:
            return mossInkPalette(for: scheme)
        }
    }

    private static func gingerCatPalette(for scheme: ColorScheme) -> ThemePalette {
        let accent = Color(red: 0.88, green: 0.48, blue: 0.24)
        let prefAccent = Color(red: 0.82, green: 0.39, blue: 0.28)
        return ThemePalette(
            launcherAccent: accent,
            preferencesAccent: prefAccent,
            danger: Color(red: 0.84, green: 0.29, blue: 0.27),
            launcherGradient: scheme == .dark
                ? [Color(red: 0.17, green: 0.12, blue: 0.10), Color(red: 0.11, green: 0.08, blue: 0.07)]
                : [Color(red: 1.0, green: 0.96, blue: 0.93), Color(red: 0.97, green: 0.92, blue: 0.88)],
            preferencesGradient: scheme == .dark
                ? [Color(red: 0.18, green: 0.13, blue: 0.11), Color(red: 0.12, green: 0.09, blue: 0.08)]
                : [Color(red: 1.0, green: 0.97, blue: 0.95), Color(red: 0.95, green: 0.90, blue: 0.86)],
            glassTintGradient: scheme == .dark
                ? [accent.opacity(0.10), Color.black.opacity(0.18)]
                : [Color(red: 1.0, green: 0.96, blue: 0.93).opacity(0.34), accent.opacity(0.06)],
            glassStroke: scheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.65),
            surfaceBackground: scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.58),
            surfaceStroke: scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.07),
            iconChipBackground: scheme == .dark ? Color.white.opacity(0.11) : Color.white.opacity(0.78),
            filterCapsuleBackground: scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.07),
            selectionBackground: scheme == .dark ? accent.opacity(0.28) : accent.opacity(0.16),
            selectionStroke: scheme == .dark ? accent.opacity(0.54) : accent.opacity(0.38),
            preferencesPanelBackground: scheme == .dark ? prefAccent.opacity(0.18) : prefAccent.opacity(0.10),
            preferencesPanelStroke: scheme == .dark ? prefAccent.opacity(0.40) : prefAccent.opacity(0.24)
        )
    }

    private static func mistBluePalette(for scheme: ColorScheme) -> ThemePalette {
        let accent = Color(red: 0.27, green: 0.45, blue: 0.78)
        let prefAccent = Color(red: 0.20, green: 0.54, blue: 0.56)
        return ThemePalette(
            launcherAccent: accent,
            preferencesAccent: prefAccent,
            danger: Color(red: 0.86, green: 0.24, blue: 0.22),
            launcherGradient: scheme == .dark
                ? [Color(red: 0.11, green: 0.14, blue: 0.20), Color(red: 0.08, green: 0.10, blue: 0.15)]
                : [Color(red: 0.95, green: 0.97, blue: 1.0), Color(red: 0.91, green: 0.94, blue: 0.98)],
            preferencesGradient: scheme == .dark
                ? [Color(red: 0.13, green: 0.15, blue: 0.21), Color(red: 0.09, green: 0.11, blue: 0.16)]
                : [Color(red: 0.96, green: 0.98, blue: 1.0), Color(red: 0.92, green: 0.95, blue: 0.99)],
            glassTintGradient: scheme == .dark
                ? [accent.opacity(0.11), Color.black.opacity(0.18)]
                : [Color(red: 0.95, green: 0.97, blue: 1.0).opacity(0.34), accent.opacity(0.06)],
            glassStroke: scheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.68),
            surfaceBackground: scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.58),
            surfaceStroke: scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.07),
            iconChipBackground: scheme == .dark ? Color.white.opacity(0.11) : Color.white.opacity(0.78),
            filterCapsuleBackground: scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.07),
            selectionBackground: scheme == .dark ? accent.opacity(0.28) : accent.opacity(0.16),
            selectionStroke: scheme == .dark ? accent.opacity(0.54) : accent.opacity(0.38),
            preferencesPanelBackground: scheme == .dark ? prefAccent.opacity(0.18) : prefAccent.opacity(0.10),
            preferencesPanelStroke: scheme == .dark ? prefAccent.opacity(0.40) : prefAccent.opacity(0.24)
        )
    }

    private static func graphiteAmberPalette(for scheme: ColorScheme) -> ThemePalette {
        let accent = Color(red: 0.82, green: 0.58, blue: 0.24)
        let prefAccent = Color(red: 0.56, green: 0.62, blue: 0.72)
        return ThemePalette(
            launcherAccent: accent,
            preferencesAccent: prefAccent,
            danger: Color(red: 0.85, green: 0.34, blue: 0.29),
            launcherGradient: scheme == .dark
                ? [Color(red: 0.14, green: 0.14, blue: 0.15), Color(red: 0.09, green: 0.09, blue: 0.10)]
                : [Color(red: 0.97, green: 0.96, blue: 0.95), Color(red: 0.93, green: 0.92, blue: 0.90)],
            preferencesGradient: scheme == .dark
                ? [Color(red: 0.15, green: 0.16, blue: 0.18), Color(red: 0.10, green: 0.11, blue: 0.13)]
                : [Color(red: 0.97, green: 0.97, blue: 0.96), Color(red: 0.92, green: 0.92, blue: 0.92)],
            glassTintGradient: scheme == .dark
                ? [Color.white.opacity(0.04), Color.black.opacity(0.22)]
                : [Color(red: 0.98, green: 0.97, blue: 0.95).opacity(0.34), accent.opacity(0.05)],
            glassStroke: scheme == .dark ? Color.white.opacity(0.13) : Color.white.opacity(0.65),
            surfaceBackground: scheme == .dark ? Color.white.opacity(0.07) : Color.white.opacity(0.56),
            surfaceStroke: scheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.07),
            iconChipBackground: scheme == .dark ? Color.white.opacity(0.10) : Color.white.opacity(0.78),
            filterCapsuleBackground: scheme == .dark ? Color.white.opacity(0.13) : Color.black.opacity(0.07),
            selectionBackground: scheme == .dark ? accent.opacity(0.26) : accent.opacity(0.15),
            selectionStroke: scheme == .dark ? accent.opacity(0.50) : accent.opacity(0.35),
            preferencesPanelBackground: scheme == .dark ? prefAccent.opacity(0.16) : prefAccent.opacity(0.10),
            preferencesPanelStroke: scheme == .dark ? prefAccent.opacity(0.36) : prefAccent.opacity(0.24)
        )
    }

    private static func mossInkPalette(for scheme: ColorScheme) -> ThemePalette {
        let accent = Color(red: 0.30, green: 0.56, blue: 0.42)
        let prefAccent = Color(red: 0.36, green: 0.54, blue: 0.43)
        return ThemePalette(
            launcherAccent: accent,
            preferencesAccent: prefAccent,
            danger: Color(red: 0.82, green: 0.33, blue: 0.30),
            launcherGradient: scheme == .dark
                ? [Color(red: 0.10, green: 0.14, blue: 0.12), Color(red: 0.07, green: 0.10, blue: 0.08)]
                : [Color(red: 0.95, green: 0.98, blue: 0.96), Color(red: 0.91, green: 0.94, blue: 0.92)],
            preferencesGradient: scheme == .dark
                ? [Color(red: 0.12, green: 0.14, blue: 0.12), Color(red: 0.08, green: 0.10, blue: 0.09)]
                : [Color(red: 0.96, green: 0.98, blue: 0.96), Color(red: 0.92, green: 0.95, blue: 0.92)],
            glassTintGradient: scheme == .dark
                ? [accent.opacity(0.10), Color.black.opacity(0.18)]
                : [Color(red: 0.95, green: 0.98, blue: 0.96).opacity(0.34), accent.opacity(0.06)],
            glassStroke: scheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.66),
            surfaceBackground: scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.58),
            surfaceStroke: scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.07),
            iconChipBackground: scheme == .dark ? Color.white.opacity(0.11) : Color.white.opacity(0.78),
            filterCapsuleBackground: scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.07),
            selectionBackground: scheme == .dark ? accent.opacity(0.28) : accent.opacity(0.16),
            selectionStroke: scheme == .dark ? accent.opacity(0.54) : accent.opacity(0.38),
            preferencesPanelBackground: scheme == .dark ? prefAccent.opacity(0.18) : prefAccent.opacity(0.10),
            preferencesPanelStroke: scheme == .dark ? prefAccent.opacity(0.40) : prefAccent.opacity(0.24)
        )
    }
}
