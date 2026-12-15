import AppKit
import SwiftUI

struct FileSearchPreferencesView: View {
    let theme: AppTheme
    @Binding var settings: FileSearchSettings
    @Environment(\.colorScheme) private var colorScheme

    private let depthOptions = [3, 4, 5]

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    var body: some View {
        PreferenceCardGroup(theme: theme) {
            PreferenceToggleRow(
                title: L10n.fileSearchEnabledTitle,
                subtitle: L10n.fileSearchEnabledSubtitle,
                symbol: "doc.text.magnifyingglass",
                theme: theme,
                isOn: $settings.enabled
            )

            if settings.enabled {
                PreferenceGroupDivider()

                depthRow

                PreferenceGroupDivider()

                directoriesSection
            }
        }
        .animation(.snappy(duration: 0.22), value: settings.enabled)
    }

    private var depthRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.3.layers.3d.down.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.preferencesAccent)
                .frame(width: 30, height: 30)
                .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.fileSearchDepthTitle)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text(L10n.fileSearchDepthSubtitle)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("", selection: $settings.maxDepth) {
                ForEach(depthOptions, id: \.self) { depth in
                    Text("\(depth)").tag(depth)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 120)
        }
        .preferencePanelRow(palette: palette)
    }

    private var directoriesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "folder")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.preferencesAccent)
                    .frame(width: 30, height: 30)
                    .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.fileSearchFoldersTitle)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                    Text(L10n.fileSearchFoldersSubtitle)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if settings.directories != FileSearchSettings.defaultDirectories {
                    Button(L10n.fileSearchFoldersReset) {
                        settings.directories = FileSearchSettings.defaultDirectories
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Button {
                    pickFolder()
                } label: {
                    Label(L10n.fileSearchFoldersAdd, systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if settings.directories.isEmpty {
                Text(L10n.fileSearchFoldersEmpty)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 42)
            } else {
                VStack(spacing: 6) {
                    ForEach(settings.directories, id: \.self) { folder in
                        HStack(spacing: 8) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)

                            Text(folder)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Spacer()

                            Button {
                                removeFolder(folder)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help(L10n.fileSearchFoldersRemove)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                    }
                }
                .padding(.leading, 42)
            }
        }
        .preferencePanelRow(palette: palette)
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        panel.directoryURL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        guard panel.runModal() == .OK else { return }

        let added = panel.urls.map { FileSearchSettings.shortenedPath($0.path) }
        settings.directories = FileSearchSettings.normalizedDirectories(settings.directories + added)
    }

    private func removeFolder(_ folder: String) {
        settings.directories.removeAll { $0 == folder }
    }
}
