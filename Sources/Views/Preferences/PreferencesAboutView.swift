import AppKit
import SwiftUI

struct PreferenceAboutSectionView: View {
    let theme: AppTheme

    @ObservedObject private var lang = LanguageManager.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var copiedVersionInfo = false

    private var appName: String {
        if let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, !name.isEmpty {
            return name
        }
        #if MEOW_VOICE
        return "Miao"
        #else
        return "Meow"
        #endif
    }

    private var isVoiceEdition: Bool {
        #if MEOW_VOICE
        true
        #else
        false
        #endif
    }

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
    }

    private var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-"
    }

    private var versionSummary: String {
        version == "-"
            ? L10n.prefsAboutDevelopment
            : "\(L10n.prefsAboutVersion) \(version) · \(L10n.prefsAboutBuild) \(build)"
    }

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    var body: some View {
        let _ = lang.refreshToken
        VStack(spacing: 16) {
            heroCard
            detailsCard

            Text(L10n.prefsAboutFooter)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
                .padding(.top, 2)
        }
        .frame(maxWidth: 540)
    }

    private var heroCard: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                palette.preferencesAccent.opacity(colorScheme == .dark ? 0.24 : 0.16),
                                palette.preferencesAccent.opacity(0),
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: 60
                        )
                    )
                    .frame(width: 112, height: 112)

                Group {
                    if let icon = NSImage(named: NSImage.applicationIconName) {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                    } else {
                        Image(systemName: "pawprint.fill")
                            .resizable()
                            .scaledToFit()
                            .padding(16)
                            .foregroundStyle(palette.preferencesAccent)
                            .background(
                                palette.iconChipBackground,
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                            )
                    }
                }
                .frame(width: 82, height: 82)
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.14), radius: 10, y: 4)
                .accessibilityHidden(true)
            }
            .padding(.top, -6)

            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Text(appName)
                        .font(.system(size: 27, weight: .bold, design: .rounded))

                    if isVoiceEdition {
                        Text(L10n.prefsAboutVoiceEdition)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(palette.preferencesAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.iconChipBackground, in: Capsule())
                    }
                }

                Text(L10n.prefsAboutTagline)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Button(action: copyVersionDiagnostics) {
                HStack(spacing: 6) {
                    Text(copiedVersionInfo ? L10n.prefsAboutVersionCopied : versionSummary)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Image(systemName: copiedVersionInfo ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(copiedVersionInfo ? palette.preferencesAccent : .secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(
                            copiedVersionInfo
                                ? palette.iconChipBackground
                                : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05)
                        )
                )
                .overlay(
                    Capsule()
                        .stroke(
                            copiedVersionInfo
                                ? palette.preferencesAccent.opacity(0.35)
                                : palette.surfaceStroke.opacity(0.8),
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(.plain)
            .help(L10n.prefsAboutVersionCopyHelp)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 24)
        .background(palette.surfaceBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(palette.surfaceStroke, lineWidth: 1)
        )
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            infoRow(
                icon: "lock.shield.fill",
                title: L10n.prefsAboutPrivacy,
                subtitle: L10n.prefsAboutPrivacySubtitle
            ) {
                EmptyView()
            }

            rowDivider

            infoRow(
                icon: "chevron.left.forwardslash.chevron.right",
                title: L10n.prefsAboutRepo,
                subtitle: "github.com/magalab/meow"
            ) {
                Button(L10n.prefsAboutOpenRepo) {
                    openURL("https://github.com/magalab/meow")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            rowDivider

            infoRow(
                icon: "sparkles",
                title: L10n.prefsAboutReleases,
                subtitle: L10n.prefsAboutReleasesSubtitle
            ) {
                HStack(spacing: 8) {
                    Button(L10n.prefsAboutOpenReleases) {
                        openURL("https://github.com/magalab/meow/releases")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(L10n.prefsAboutOpenIssues) {
                        openURL("https://github.com/magalab/meow/issues")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .background(palette.surfaceBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(palette.surfaceStroke, lineWidth: 1)
        )
    }

    private var rowDivider: some View {
        Divider()
            .padding(.leading, 58)
            .padding(.trailing, 18)
    }

    private func infoRow<Trailing: View>(
        icon: String,
        title: String,
        subtitle: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.preferencesAccent)
                .frame(width: 28, height: 28)
                .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Text(subtitle)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            trailing()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private func openURL(_ string: String) {
        if let url = URL(string: string) {
            NSWorkspace.shared.open(url)
        }
    }

    private func copyVersionDiagnostics() {
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let info = "\(appName) \(version) (\(build)) · macOS \(osVersion)"
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(info, forType: .string)

        withAnimation(.snappy(duration: 0.2)) {
            copiedVersionInfo = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation(.snappy(duration: 0.2)) {
                copiedVersionInfo = false
            }
        }
    }
}
