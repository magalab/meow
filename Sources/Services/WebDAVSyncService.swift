import CryptoKit
import Foundation
import MeowAI
import MeowClipboard
import MeowWebDAV

@MainActor
final class WebDAVSyncService: ObservableObject {
    typealias ClientFactory = @Sendable (WebDAVConfiguration) throws -> any WebDAVClientProtocol

    @Published private(set) var isSyncing = false
    @Published private(set) var isTestingConnection = false
    @Published private(set) var lastStatusMessage: String?
    @Published private(set) var lastErrorMessage: String?
    @Published private(set) var lastSyncSummary: WebDAVSyncSummary?

    let storageDirectory: URL
    var backupsDirectory: URL {
        storageDirectory.appendingPathComponent("Backups", isDirectory: true)
    }

    private let credentialStore: any WebDAVCredentialStoring
    private let clientFactory: ClientFactory
    private let fileManager: FileManager
    private let now: @Sendable () -> Date
    private let debounceDuration: Duration
    private let maxBackupCount: Int

    private var localState: WebDAVSyncLocalState
    private var debouncedSyncTask: Task<Void, Never>?
    private var isApplyingRemoteUpdate = false

    private var stateFileURL: URL {
        storageDirectory.appendingPathComponent("state.json", isDirectory: false)
    }

    init(
        credentialStore: any WebDAVCredentialStoring = WebDAVCredentialStore(),
        clientFactory: @escaping ClientFactory = { try WebDAVClient(configuration: $0) },
        storageDirectory: URL = WebDAVSyncService.defaultStorageDirectory(),
        fileManager: FileManager = .default,
        now: @escaping @Sendable () -> Date = Date.init,
        debounceDuration: Duration = .seconds(4),
        maxBackupCount: Int = 10
    ) {
        self.credentialStore = credentialStore
        self.clientFactory = clientFactory
        self.storageDirectory = storageDirectory
        self.fileManager = fileManager
        self.now = now
        self.debounceDuration = debounceDuration
        self.maxBackupCount = maxBackupCount
        self.localState = Self.loadLocalState(from: storageDirectory.appendingPathComponent("state.json"))
    }

    static func defaultStorageDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("Meow", isDirectory: true)
            .appendingPathComponent("WebDAVSync", isDirectory: true)
    }

    // MARK: - Credentials

    func loadPassword() -> String {
        (try? credentialStore.password()) ?? ""
    }

    @discardableResult
    func savePassword(_ password: String) -> Bool {
        do {
            try credentialStore.save(password: password)
            return true
        } catch {
            MeowLog.webdavSync.error("Failed to save WebDAV password to Keychain: \(error.localizedDescription, privacy: .public)")
            lastErrorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: - Local Change Tracking & Debounced Auto-Sync

    func observeSettingsChange(
        _ settings: AppSettings,
        currentSettings: @escaping @MainActor () -> AppSettings,
        applyMergedSettings: @escaping @MainActor (AppSettings) -> Void
    ) {
        guard !isApplyingRemoteUpdate else { return }

        let changedModules = recordLocalModuleHashes(from: settings, markNewAsModified: true)
        guard !changedModules.isEmpty else { return }

        let syncSettings = settings.webDAVSync
        guard syncSettings.enabled, syncSettings.autoSyncEnabled, syncSettings.isConfigured else { return }
        let relevantChanges = changedModules.intersection(syncSettings.enabledModules)
        guard !relevantChanges.isEmpty else { return }

        debouncedSyncTask?.cancel()
        debouncedSyncTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(for: self.debounceDuration)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            let latestSettings = currentSettings()
            guard latestSettings.webDAVSync.enabled,
                  latestSettings.webDAVSync.autoSyncEnabled,
                  latestSettings.webDAVSync.isConfigured
            else {
                return
            }
            _ = try? await self.sync(
                currentSettings: latestSettings,
                mode: .merge,
                applyMergedSettings: applyMergedSettings
            )
        }
    }

    func cancelPendingAutoSync() {
        debouncedSyncTask?.cancel()
        debouncedSyncTask = nil
    }

    // MARK: - Connection Test

    func testConnection(settings: WebDAVSyncSettings, passwordOverride: String? = nil) async -> Result<Void, Error> {
        isTestingConnection = true
        lastErrorMessage = nil
        lastStatusMessage = nil
        defer { isTestingConnection = false }

        do {
            let client = try makeClient(for: settings, passwordOverride: passwordOverride)
            try await client.testConnection()
            lastStatusMessage = L10n.webdavConnectionSuccess
            return .success(())
        } catch {
            lastErrorMessage = error.localizedDescription
            return .failure(error)
        }
    }

    // MARK: - Sync Execution

    @discardableResult
    func sync(
        currentSettings: AppSettings,
        mode: WebDAVSyncMode = .merge,
        passwordOverride: String? = nil,
        applyMergedSettings: @MainActor (AppSettings) -> Void
    ) async throws -> WebDAVSyncSummary {
        guard !isSyncing else {
            return lastSyncSummary ?? WebDAVSyncSummary(
                pushedModules: [],
                pulledModules: [],
                skippedModules: [],
                syncedAt: now(),
                backupURL: nil
            )
        }

        let syncSettings = currentSettings.webDAVSync
        guard syncSettings.isConfigured else {
            lastErrorMessage = WebDAVSyncError.notConfigured.localizedDescription
            throw WebDAVSyncError.notConfigured
        }
        let selectedModules = WebDAVSyncModule.allCases.filter { syncSettings.enabledModules.contains($0) }
        guard !selectedModules.isEmpty else {
            lastErrorMessage = WebDAVSyncError.noModulesSelected.localizedDescription
            throw WebDAVSyncError.noModulesSelected
        }

        debouncedSyncTask?.cancel()
        debouncedSyncTask = nil

        isSyncing = true
        lastErrorMessage = nil
        defer { isSyncing = false }

        do {
            // Ensure current local hashes are recorded before comparing.
            _ = recordLocalModuleHashes(from: currentSettings, markNewAsModified: false)

            let client = try makeClient(for: syncSettings, passwordOverride: passwordOverride)
            let remoteRoot = syncSettings.normalizedRemotePath
            let remoteModulesDir = "\(remoteRoot)/modules"
            let manifestPath = "\(remoteRoot)/manifest.json"

            let remoteManifestData = try await client.get(manifestPath)
            var manifest: WebDAVSyncManifest
            if let remoteManifestData {
                manifest = try Self.makeDecoder().decode(WebDAVSyncManifest.self, from: remoteManifestData)
            } else {
                if mode == .forcePull {
                    throw WebDAVSyncError.remoteManifestMissing
                }
                manifest = WebDAVSyncManifest(
                    updatedAt: now(),
                    updatedByDeviceID: syncSettings.deviceID
                )
            }

            let syncTimestamp = now()
            var mergedSettings = currentSettings
            var pushedModules: [WebDAVSyncModule] = []
            var pulledModules: [WebDAVSyncModule] = []
            var skippedModules: [WebDAVSyncModule] = []
            var pendingPushes: [(WebDAVSyncModule, Data, String)] = []

            for module in selectedModules {
                let localPayloadData = try encodeModulePayload(module, from: currentSettings)
                let localHash = Self.sha256Hex(localPayloadData)
                let localModuleState = localState.modules[module.rawValue]
                let remoteEntry = manifest.entry(for: module)

                let action = decideAction(
                    mode: mode,
                    localHash: localHash,
                    localState: localModuleState,
                    remoteEntry: remoteEntry
                )

                switch action {
                case .skip:
                    skippedModules.append(module)
                    localState.modules[module.rawValue] = WebDAVSyncModuleLocalState(
                        lastSyncedHash: localHash,
                        lastObservedHash: localHash,
                        localUpdatedAt: localModuleState?.localUpdatedAt ?? syncTimestamp
                    )

                case .push:
                    pendingPushes.append((module, localPayloadData, localHash))

                case .pull:
                    let modulePath = "\(remoteModulesDir)/\(module.remoteFilename)"
                    guard let remoteData = try await client.get(modulePath) else {
                        skippedModules.append(module)
                        continue
                    }
                    try applyModuleEnvelopeData(remoteData, for: module, into: &mergedSettings)
                    let updatedPayloadData = try encodeModulePayload(module, from: mergedSettings)
                    let updatedHash = Self.sha256Hex(updatedPayloadData)
                    pulledModules.append(module)
                    localState.modules[module.rawValue] = WebDAVSyncModuleLocalState(
                        lastSyncedHash: updatedHash,
                        lastObservedHash: updatedHash,
                        localUpdatedAt: remoteEntry?.updatedAt ?? syncTimestamp
                    )
                }
            }

            var backupURL: URL?
            if !pulledModules.isEmpty {
                backupURL = saveLocalBackupSnapshot(currentSettings, timestamp: syncTimestamp)
            }

            if !pendingPushes.isEmpty {
                try await client.ensureDirectory(remoteModulesDir)
                for (module, payloadData, payloadHash) in pendingPushes {
                    let envelopeData = try wrapEnvelope(
                        module: module,
                        payloadData: payloadData,
                        updatedAt: syncTimestamp,
                        deviceID: syncSettings.deviceID
                    )
                    let modulePath = "\(remoteModulesDir)/\(module.remoteFilename)"
                    try await client.put(envelopeData, to: modulePath, contentType: "application/json; charset=utf-8")
                    manifest.setEntry(
                        WebDAVSyncModuleEntry(
                            updatedAt: syncTimestamp,
                            sha256: payloadHash,
                            deviceID: syncSettings.deviceID
                        ),
                        for: module
                    )
                    pushedModules.append(module)
                    localState.modules[module.rawValue] = WebDAVSyncModuleLocalState(
                        lastSyncedHash: payloadHash,
                        lastObservedHash: payloadHash,
                        localUpdatedAt: syncTimestamp
                    )
                }

                manifest.updatedAt = syncTimestamp
                manifest.updatedByDeviceID = syncSettings.deviceID
                let manifestData = try Self.makeEncoder().encode(manifest)
                try await client.put(manifestData, to: manifestPath, contentType: "application/json; charset=utf-8")
            }

            persistLocalState()

            mergedSettings.webDAVSync.lastSyncedAt = syncTimestamp
            if !pulledModules.isEmpty || currentSettings.webDAVSync.lastSyncedAt != syncTimestamp {
                isApplyingRemoteUpdate = true
                defer { isApplyingRemoteUpdate = false }
                applyMergedSettings(mergedSettings)
            }

            let summary = WebDAVSyncSummary(
                pushedModules: pushedModules,
                pulledModules: pulledModules,
                skippedModules: skippedModules,
                syncedAt: syncTimestamp,
                backupURL: backupURL
            )
            lastSyncSummary = summary
            lastStatusMessage = formatSummaryMessage(summary)
            return summary
        } catch {
            MeowLog.webdavSync.error("WebDAV sync failed: \(error.localizedDescription, privacy: .public)")
            lastErrorMessage = error.localizedDescription
            throw error
        }
    }

    // MARK: - Decision Logic

    private enum ModuleSyncAction {
        case skip
        case push
        case pull
    }

    private func decideAction(
        mode: WebDAVSyncMode,
        localHash: String,
        localState: WebDAVSyncModuleLocalState?,
        remoteEntry: WebDAVSyncModuleEntry?
    ) -> ModuleSyncAction {
        switch mode {
        case .forcePush:
            if remoteEntry?.sha256 == localHash {
                return .skip
            }
            return .push

        case .forcePull:
            guard let remoteEntry else { return .skip }
            if remoteEntry.sha256 == localHash {
                return .skip
            }
            return .pull

        case .merge:
            guard let remoteEntry else {
                return .push
            }
            if remoteEntry.sha256 == localHash {
                return .skip
            }
            let lastSyncedHash = localState?.lastSyncedHash
            let localChanged = lastSyncedHash != localHash
            let remoteChanged = lastSyncedHash != remoteEntry.sha256

            if !localChanged && remoteChanged {
                return .pull
            }
            if localChanged && !remoteChanged {
                return .push
            }

            let localUpdatedAt = localState?.localUpdatedAt ?? .distantPast
            return localUpdatedAt > remoteEntry.updatedAt ? .push : .pull
        }
    }

    // MARK: - Module Serialization

    private func recordLocalModuleHashes(from settings: AppSettings, markNewAsModified: Bool) -> Set<WebDAVSyncModule> {
        let timestamp = now()
        var changed: Set<WebDAVSyncModule> = []

        for module in WebDAVSyncModule.allCases {
            guard let payloadData = try? encodeModulePayload(module, from: settings) else { continue }
            let hash = Self.sha256Hex(payloadData)
            if var existing = localState.modules[module.rawValue] {
                if existing.lastObservedHash != hash {
                    existing.lastObservedHash = hash
                    existing.localUpdatedAt = timestamp
                    localState.modules[module.rawValue] = existing
                    changed.insert(module)
                }
            } else {
                // First observation on a fresh device starts with distantPast so an existing
                // remote manifest wins on initial merge instead of getting overwritten.
                localState.modules[module.rawValue] = WebDAVSyncModuleLocalState(
                    lastSyncedHash: nil,
                    lastObservedHash: hash,
                    localUpdatedAt: markNewAsModified ? timestamp : .distantPast
                )
                if markNewAsModified {
                    changed.insert(module)
                }
            }
        }

        if !changed.isEmpty {
            persistLocalState()
        }
        return changed
    }

    private func encodeModulePayload(_ module: WebDAVSyncModule, from settings: AppSettings) throws -> Data {
        let encoder = Self.makeEncoder()
        switch module {
        case .appearance:
            return try encoder.encode(settings.appearance)
        case .hotkeys:
            return try encoder.encode(settings.hotkeys)
        case .clipboard:
            return try encoder.encode(settings.clipboard)
        case .ai:
            var sanitizedAI = settings.ai
            sanitizedAI.apiKey = ""
            return try encoder.encode(sanitizedAI)
        case .fileHosting:
            return try encoder.encode(settings.fileHosting)
        case .healthReminder:
            return try encoder.encode(settings.healthReminder)
        case .keepAwake:
            return try encoder.encode(settings.keepAwake)
        case .systemMonitor:
            return try encoder.encode(settings.systemMonitor)
        }
    }

    private func wrapEnvelope(
        module: WebDAVSyncModule,
        payloadData: Data,
        updatedAt: Date,
        deviceID: String
    ) throws -> Data {
        let decoder = Self.makeDecoder()
        let encoder = Self.makeEncoder()
        switch module {
        case .appearance:
            let payload = try decoder.decode(AppearanceSettings.self, from: payloadData)
            return try encoder.encode(WebDAVSyncEnvelope(module: module, updatedAt: updatedAt, deviceID: deviceID, payload: payload))
        case .hotkeys:
            let payload = try decoder.decode(HotkeySettings.self, from: payloadData)
            return try encoder.encode(WebDAVSyncEnvelope(module: module, updatedAt: updatedAt, deviceID: deviceID, payload: payload))
        case .clipboard:
            let payload = try decoder.decode(ClipboardSettings.self, from: payloadData)
            return try encoder.encode(WebDAVSyncEnvelope(module: module, updatedAt: updatedAt, deviceID: deviceID, payload: payload))
        case .ai:
            let payload = try decoder.decode(AISettings.self, from: payloadData)
            return try encoder.encode(WebDAVSyncEnvelope(module: module, updatedAt: updatedAt, deviceID: deviceID, payload: payload))
        case .fileHosting:
            let payload = try decoder.decode(FileHostSettings.self, from: payloadData)
            return try encoder.encode(WebDAVSyncEnvelope(module: module, updatedAt: updatedAt, deviceID: deviceID, payload: payload))
        case .healthReminder:
            let payload = try decoder.decode(HealthReminderSettings.self, from: payloadData)
            return try encoder.encode(WebDAVSyncEnvelope(module: module, updatedAt: updatedAt, deviceID: deviceID, payload: payload))
        case .keepAwake:
            let payload = try decoder.decode(KeepAwakeSettings.self, from: payloadData)
            return try encoder.encode(WebDAVSyncEnvelope(module: module, updatedAt: updatedAt, deviceID: deviceID, payload: payload))
        case .systemMonitor:
            let payload = try decoder.decode(SystemMonitorSettings.self, from: payloadData)
            return try encoder.encode(WebDAVSyncEnvelope(module: module, updatedAt: updatedAt, deviceID: deviceID, payload: payload))
        }
    }

    private func applyModuleEnvelopeData(
        _ data: Data,
        for module: WebDAVSyncModule,
        into settings: inout AppSettings
    ) throws {
        let decoder = Self.makeDecoder()
        switch module {
        case .appearance:
            let envelope = try decoder.decode(WebDAVSyncEnvelope<AppearanceSettings>.self, from: data)
            settings.appearance = envelope.payload
        case .hotkeys:
            let envelope = try decoder.decode(WebDAVSyncEnvelope<HotkeySettings>.self, from: data)
            settings.hotkeys = envelope.payload
        case .clipboard:
            let envelope = try decoder.decode(WebDAVSyncEnvelope<ClipboardSettings>.self, from: data)
            settings.clipboard = envelope.payload
        case .ai:
            let envelope = try decoder.decode(WebDAVSyncEnvelope<AISettings>.self, from: data)
            let localAPIKey = settings.ai.apiKey
            var updatedAI = envelope.payload
            updatedAI.apiKey = localAPIKey
            settings.ai = updatedAI
        case .fileHosting:
            let envelope = try decoder.decode(WebDAVSyncEnvelope<FileHostSettings>.self, from: data)
            settings.fileHosting = envelope.payload
        case .healthReminder:
            let envelope = try decoder.decode(WebDAVSyncEnvelope<HealthReminderSettings>.self, from: data)
            settings.healthReminder = envelope.payload
        case .keepAwake:
            let envelope = try decoder.decode(WebDAVSyncEnvelope<KeepAwakeSettings>.self, from: data)
            settings.keepAwake = envelope.payload
        case .systemMonitor:
            let envelope = try decoder.decode(WebDAVSyncEnvelope<SystemMonitorSettings>.self, from: data)
            settings.systemMonitor = envelope.payload.normalized
        }
    }

    // MARK: - Client & Persistence Helpers

    private func makeClient(
        for settings: WebDAVSyncSettings,
        passwordOverride: String?
    ) throws -> any WebDAVClientProtocol {
        guard let url = URL(string: settings.trimmedServerURL) else {
            throw WebDAVSyncError.invalidServerURL
        }
        let password = passwordOverride ?? ((try? credentialStore.password()) ?? "")
        let config = WebDAVConfiguration(
            baseURL: url,
            username: settings.username.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password
        )
        return try clientFactory(config)
    }

    private func saveLocalBackupSnapshot(_ settings: AppSettings, timestamp: Date) -> URL? {
        do {
            try fileManager.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
            var sanitized = settings
            sanitized.ai.apiKey = ""
            let data = try Self.makePrettyEncoder().encode(sanitized)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            let safeTimestamp = formatter.string(from: timestamp)
                .replacingOccurrences(of: ":", with: "-")
            let fileURL = backupsDirectory.appendingPathComponent("settings-\(safeTimestamp).json")
            try data.write(to: fileURL, options: .atomic)
            pruneOldBackups()
            return fileURL
        } catch {
            MeowLog.webdavSync.error("Failed to write WebDAV sync backup: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func pruneOldBackups() {
        guard maxBackupCount > 0,
              let files = try? fileManager.contentsOfDirectory(
                  at: backupsDirectory,
                  includingPropertiesForKeys: [.contentModificationDateKey],
                  options: .skipsHiddenFiles
              )
        else {
            return
        }
        let jsonFiles = files
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        guard jsonFiles.count > maxBackupCount else { return }
        for file in jsonFiles.dropFirst(maxBackupCount) {
            try? fileManager.removeItem(at: file)
        }
    }

    private func persistLocalState() {
        do {
            try fileManager.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
            let data = try Self.makeEncoder().encode(localState)
            try data.write(to: stateFileURL, options: .atomic)
        } catch {
            MeowLog.webdavSync.error("Failed to persist WebDAV sync state: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func loadLocalState(from url: URL) -> WebDAVSyncLocalState {
        guard let data = try? Data(contentsOf: url),
              let state = try? makeDecoder().decode(WebDAVSyncLocalState.self, from: data)
        else {
            return WebDAVSyncLocalState()
        }
        return state
    }

    private func formatSummaryMessage(_ summary: WebDAVSyncSummary) -> String {
        if !summary.hasChanges {
            return L10n.webdavStatusUpToDate
        }
        return L10n.webdavStatusSynced(
            pushed: summary.pushedModules.count,
            pulled: summary.pulledModules.count
        )
    }

    private static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makePrettyEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
