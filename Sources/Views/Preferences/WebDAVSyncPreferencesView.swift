import AppKit
import SwiftUI

struct WebDAVSyncPreferencesView: View {
    @Binding var appSettings: AppSettings
    @ObservedObject var service: WebDAVSyncService
    let theme: AppTheme

    @State private var password = ""
    @Environment(\.colorScheme) private var colorScheme

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    private var syncSettings: Binding<WebDAVSyncSettings> {
        $appSettings.webDAVSync
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PreferenceCardGroup(theme: theme) {
                PreferenceToggleRow(
                    title: L10n.webdavEnabledTitle,
                    subtitle: L10n.webdavEnabledSubtitle,
                    symbol: "arrow.triangle.2.circlepath.icloud",
                    theme: theme,
                    isOn: syncSettings.enabled
                )
            }

            serverConfigurationCard
            syncBehaviorCard
            syncedModulesCard
            actionsCard
        }
        .onAppear {
            password = service.loadPassword()
        }
        .onDisappear {
            service.savePassword(password)
        }
    }

    // MARK: - Server Configuration

    private var serverConfigurationCard: some View {
        PreferenceCardGroup(theme: theme) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.webdavServerSectionTitle)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text(L10n.webdavServerURL)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                        TextField(L10n.webdavServerURLPlaceholder, text: syncSettings.serverURL)
                            .textFieldStyle(.roundedBorder)
                    }

                    GridRow {
                        Text(L10n.webdavUsername)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                        TextField("", text: syncSettings.username)
                            .textFieldStyle(.roundedBorder)
                    }

                    GridRow {
                        Text(L10n.webdavPassword)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                        SecureField("", text: $password)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                service.savePassword(password)
                            }
                    }

                    GridRow {
                        Text(L10n.webdavRemotePath)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                        TextField(L10n.webdavRemotePathPlaceholder, text: syncSettings.remotePath)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                HStack(spacing: 10) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text(L10n.webdavPasswordHint)
                        .font(.system(size: 11.5, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        runTestConnection()
                    } label: {
                        if service.isTestingConnection {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.small)
                                Text(L10n.webdavTestingConnection)
                            }
                        } else {
                            Label(L10n.webdavTestConnection, systemImage: "network")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(service.isTestingConnection || !appSettings.webDAVSync.isConfigured)
                }
            }
            .padding(14)
        }
    }

    // MARK: - Behavior

    private var syncBehaviorCard: some View {
        PreferenceCardGroup(theme: theme) {
            PreferenceToggleRow(
                title: L10n.webdavAutoSyncTitle,
                subtitle: L10n.webdavAutoSyncSubtitle,
                symbol: "bolt.horizontal.circle",
                theme: theme,
                isOn: syncSettings.autoSyncEnabled
            )

            PreferenceGroupDivider()

            PreferenceToggleRow(
                title: L10n.webdavSyncOnLaunchTitle,
                subtitle: L10n.webdavSyncOnLaunchSubtitle,
                symbol: "power.circle",
                theme: theme,
                isOn: syncSettings.syncOnLaunch
            )
        }
    }

    // MARK: - Modules

    private var syncedModulesCard: some View {
        PreferenceCardGroup(theme: theme) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(L10n.webdavModulesSectionTitle)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                }

                Text(L10n.webdavModulesSecurityNote)
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 0) {
                    ForEach(Array(WebDAVSyncModule.allCases.enumerated()), id: \.element.id) { index, module in
                        if index > 0 {
                            Divider()
                                .opacity(0.45)
                                .padding(.vertical, 6)
                        }
                        Toggle(isOn: bindingForModule(module)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(module.displayName)
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                Text(module.subtitle)
                                    .font(.system(size: 11.5, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                }
                .padding(.top, 2)
            }
            .padding(14)
        }
    }

    // MARK: - Actions & Status

    private var actionsCard: some View {
        PreferenceCardGroup(theme: theme) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L10n.webdavActionsSectionTitle)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(formattedLastSynced)
                        .font(.system(size: 11.5, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Button {
                        runSync(mode: .merge)
                    } label: {
                        if service.isSyncing {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.small)
                                Text(L10n.webdavSyncing)
                            }
                        } else {
                            Label(L10n.webdavSyncNow, systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(syncButtonsDisabled)

                    Button {
                        runSync(mode: .forcePush)
                    } label: {
                        Label(L10n.webdavPushAll, systemImage: "icloud.and.arrow.up")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(syncButtonsDisabled)

                    Button {
                        runSync(mode: .forcePull)
                    } label: {
                        Label(L10n.webdavPullAll, systemImage: "icloud.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(syncButtonsDisabled)

                    Spacer()

                    Button {
                        openBackupsFolder()
                    } label: {
                        Label(L10n.webdavOpenBackups, systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if let error = service.lastErrorMessage, !error.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.orange)
                        Text(error)
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.orange)
                            .textSelection(.enabled)
                    }
                } else if let status = service.lastStatusMessage, !status.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.preferencesAccent)
                        Text(status)
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(14)
        }
    }

    // MARK: - Helpers

    private var syncButtonsDisabled: Bool {
        service.isSyncing
            || service.isTestingConnection
            || !appSettings.webDAVSync.isConfigured
            || appSettings.webDAVSync.enabledModules.isEmpty
    }

    private var formattedLastSynced: String {
        guard let date = appSettings.webDAVSync.lastSyncedAt else {
            return L10n.webdavLastSyncedNever
        }
        let formatted = DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .short)
        return L10n.webdavLastSynced(formatted)
    }

    private func bindingForModule(_ module: WebDAVSyncModule) -> Binding<Bool> {
        Binding(
            get: { appSettings.webDAVSync.enabledModules.contains(module) },
            set: { isEnabled in
                if isEnabled {
                    appSettings.webDAVSync.enabledModules.insert(module)
                } else {
                    appSettings.webDAVSync.enabledModules.remove(module)
                }
            }
        )
    }

    private func runTestConnection() {
        service.savePassword(password)
        let settingsSnapshot = appSettings.webDAVSync
        let currentPassword = password
        Task {
            _ = await service.testConnection(settings: settingsSnapshot, passwordOverride: currentPassword)
        }
    }

    private func runSync(mode: WebDAVSyncMode) {
        service.savePassword(password)
        let settingsSnapshot = appSettings
        let currentPassword = password
        Task {
            _ = try? await service.sync(
                currentSettings: settingsSnapshot,
                mode: mode,
                passwordOverride: currentPassword,
                applyMergedSettings: { merged in
                    appSettings = merged
                }
            )
        }
    }

    private func openBackupsFolder() {
        let dir = service.backupsDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }
}
