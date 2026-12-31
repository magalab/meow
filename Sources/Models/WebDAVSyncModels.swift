import Foundation

enum WebDAVSyncModule: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case appearance
    case hotkeys
    case clipboard
    case ai
    case fileHosting
    case healthReminder
    case keepAwake
    case systemMonitor

    var id: String { rawValue }

    var remoteFilename: String {
        "\(rawValue).json"
    }

    var displayName: String {
        switch self {
        case .appearance: return L10n.webdavModuleAppearance
        case .hotkeys: return L10n.webdavModuleHotkeys
        case .clipboard: return L10n.webdavModuleClipboard
        case .ai: return L10n.webdavModuleAI
        case .fileHosting: return L10n.webdavModuleFileHosting
        case .healthReminder: return L10n.webdavModuleHealthReminder
        case .keepAwake: return L10n.webdavModuleKeepAwake
        case .systemMonitor: return L10n.webdavModuleSystemMonitor
        }
    }

    var subtitle: String {
        switch self {
        case .appearance: return L10n.webdavModuleAppearanceDesc
        case .hotkeys: return L10n.webdavModuleHotkeysDesc
        case .clipboard: return L10n.webdavModuleClipboardDesc
        case .ai: return L10n.webdavModuleAIDesc
        case .fileHosting: return L10n.webdavModuleFileHostingDesc
        case .healthReminder: return L10n.webdavModuleHealthReminderDesc
        case .keepAwake: return L10n.webdavModuleKeepAwakeDesc
        case .systemMonitor: return L10n.webdavModuleSystemMonitorDesc
        }
    }
}

struct WebDAVSyncSettings: Codable, Equatable, Sendable {
    var enabled: Bool
    var serverURL: String
    var username: String
    var remotePath: String
    var autoSyncEnabled: Bool
    var syncOnLaunch: Bool
    var enabledModules: Set<WebDAVSyncModule>
    var deviceID: String
    var lastSyncedAt: Date?

    var isConfigured: Bool {
        !trimmedServerURL.isEmpty
    }

    var trimmedServerURL: String {
        serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var normalizedRemotePath: String {
        let trimmed = remotePath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return trimmed.isEmpty ? "Meow" : trimmed
    }

    static let `default` = WebDAVSyncSettings(
        enabled: false,
        serverURL: "",
        username: "",
        remotePath: "Meow",
        autoSyncEnabled: true,
        syncOnLaunch: true,
        enabledModules: Set(WebDAVSyncModule.allCases),
        deviceID: UUID().uuidString.lowercased(),
        lastSyncedAt: nil
    )

    init(
        enabled: Bool = false,
        serverURL: String = "",
        username: String = "",
        remotePath: String = "Meow",
        autoSyncEnabled: Bool = true,
        syncOnLaunch: Bool = true,
        enabledModules: Set<WebDAVSyncModule> = Set(WebDAVSyncModule.allCases),
        deviceID: String = UUID().uuidString.lowercased(),
        lastSyncedAt: Date? = nil
    ) {
        self.enabled = enabled
        self.serverURL = serverURL
        self.username = username
        self.remotePath = remotePath
        self.autoSyncEnabled = autoSyncEnabled
        self.syncOnLaunch = syncOnLaunch
        self.enabledModules = enabledModules
        self.deviceID = deviceID.isEmpty ? UUID().uuidString.lowercased() : deviceID
        self.lastSyncedAt = lastSyncedAt
    }

    private enum CodingKeys: String, CodingKey {
        case enabled
        case serverURL
        case username
        case remotePath
        case autoSyncEnabled
        case syncOnLaunch
        case enabledModules
        case deviceID
        case lastSyncedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        serverURL = try container.decodeIfPresent(String.self, forKey: .serverURL) ?? ""
        username = try container.decodeIfPresent(String.self, forKey: .username) ?? ""
        remotePath = try container.decodeIfPresent(String.self, forKey: .remotePath) ?? "Meow"
        autoSyncEnabled = try container.decodeIfPresent(Bool.self, forKey: .autoSyncEnabled) ?? true
        syncOnLaunch = try container.decodeIfPresent(Bool.self, forKey: .syncOnLaunch) ?? true
        enabledModules = try container.decodeIfPresent(Set<WebDAVSyncModule>.self, forKey: .enabledModules)
            ?? Set(WebDAVSyncModule.allCases)
        let decodedDeviceID = try container.decodeIfPresent(String.self, forKey: .deviceID) ?? ""
        deviceID = decodedDeviceID.isEmpty ? UUID().uuidString.lowercased() : decodedDeviceID
        lastSyncedAt = try container.decodeIfPresent(Date.self, forKey: .lastSyncedAt)
    }
}

struct WebDAVSyncModuleEntry: Codable, Equatable, Sendable {
    var updatedAt: Date
    var sha256: String
    var deviceID: String
}

struct WebDAVSyncManifest: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var updatedAt: Date
    var updatedByDeviceID: String
    var modules: [String: WebDAVSyncModuleEntry]

    init(
        schemaVersion: Int = Self.currentSchemaVersion,
        updatedAt: Date = Date(),
        updatedByDeviceID: String,
        modules: [String: WebDAVSyncModuleEntry] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.updatedAt = updatedAt
        self.updatedByDeviceID = updatedByDeviceID
        self.modules = modules
    }

    func entry(for module: WebDAVSyncModule) -> WebDAVSyncModuleEntry? {
        modules[module.rawValue]
    }

    mutating func setEntry(_ entry: WebDAVSyncModuleEntry, for module: WebDAVSyncModule) {
        modules[module.rawValue] = entry
    }
}

struct WebDAVSyncEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    static var currentSchemaVersion: Int { 1 }

    var schemaVersion: Int
    var module: WebDAVSyncModule
    var updatedAt: Date
    var deviceID: String
    var payload: Payload

    init(
        schemaVersion: Int = 1,
        module: WebDAVSyncModule,
        updatedAt: Date,
        deviceID: String,
        payload: Payload
    ) {
        self.schemaVersion = schemaVersion
        self.module = module
        self.updatedAt = updatedAt
        self.deviceID = deviceID
        self.payload = payload
    }
}

struct WebDAVSyncModuleLocalState: Codable, Equatable, Sendable {
    var lastSyncedHash: String?
    var lastObservedHash: String
    var localUpdatedAt: Date
}

struct WebDAVSyncLocalState: Codable, Equatable, Sendable {
    var modules: [String: WebDAVSyncModuleLocalState]

    init(modules: [String: WebDAVSyncModuleLocalState] = [:]) {
        self.modules = modules
    }
}

enum WebDAVSyncMode: Sendable {
    case merge
    case forcePush
    case forcePull
}

struct WebDAVSyncSummary: Equatable, Sendable {
    let pushedModules: [WebDAVSyncModule]
    let pulledModules: [WebDAVSyncModule]
    let skippedModules: [WebDAVSyncModule]
    let syncedAt: Date
    let backupURL: URL?

    var hasChanges: Bool {
        !pushedModules.isEmpty || !pulledModules.isEmpty
    }
}

enum WebDAVSyncError: LocalizedError, Equatable, Sendable {
    case notConfigured
    case invalidServerURL
    case credentialUnavailable
    case noModulesSelected
    case remoteManifestMissing

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return L10n.webdavErrorNotConfigured
        case .invalidServerURL:
            return L10n.webdavErrorInvalidURL
        case .credentialUnavailable:
            return L10n.webdavErrorCredentialUnavailable
        case .noModulesSelected:
            return L10n.webdavErrorNoModulesSelected
        case .remoteManifestMissing:
            return L10n.webdavErrorRemoteMissing
        }
    }
}
