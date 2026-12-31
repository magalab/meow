import Foundation
import MeowAI
import MeowWebDAV
import Testing

#if MEOW_VOICE
@testable import Miao
#else
@testable import Meow
#endif

private final class InMemoryWebDAVServer: @unchecked Sendable {
    private let lock = NSLock()
    private var files: [String: Data] = [:]
    private var directories: Set<String> = []

    func get(_ path: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return files[normalize(path)]
    }

    func put(_ data: Data, to path: String) {
        lock.lock()
        defer { lock.unlock() }
        files[normalize(path)] = data
    }

    func delete(_ path: String) {
        lock.lock()
        defer { lock.unlock() }
        files.removeValue(forKey: normalize(path))
    }

    func ensureDirectory(_ path: String) {
        lock.lock()
        defer { lock.unlock() }
        directories.insert(normalize(path))
    }

    func allFiles() -> [String: Data] {
        lock.lock()
        defer { lock.unlock() }
        return files
    }

    private func normalize(_ path: String) -> String {
        path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}

private struct InMemoryWebDAVClient: WebDAVClientProtocol {
    let server: InMemoryWebDAVServer

    func testConnection() async throws {}

    func ensureDirectory(_ relativePath: String) async throws {
        server.ensureDirectory(relativePath)
    }

    func get(_ relativePath: String) async throws -> Data? {
        server.get(relativePath)
    }

    func put(_ data: Data, to relativePath: String, contentType: String) async throws {
        server.put(data, to: relativePath)
    }

    func delete(_ relativePath: String) async throws {
        server.delete(relativePath)
    }
}

private final class MockWebDAVCredentialStore: WebDAVCredentialStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storedPassword: String?

    init(password: String? = "test-password") {
        self.storedPassword = password
    }

    func password() throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storedPassword
    }

    func save(password: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storedPassword = password.isEmpty ? nil : password
    }

    func deletePassword() throws {
        lock.lock()
        defer { lock.unlock() }
        storedPassword = nil
    }
}

private final class MockWebDAVSecurityClient: WebDAVSecurityClient, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: Data] = [:]

    func read(service: String, account: String) throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return storage["\(service):\(account)"]
    }

    func save(_ data: Data, service: String, account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage["\(service):\(account)"] = data
    }

    func delete(service: String, account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: "\(service):\(account)")
    }
}

private final class MutableClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ initial: Date) {
        current = initial
    }

    func now() -> Date {
        lock.withLock { current }
    }

    func set(_ date: Date) {
        lock.withLock { current = date }
    }
}

@MainActor
struct WebDAVSyncTests {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("meow-webdav-sync-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("AppSettings decodes legacy payload without webDAVSync key")
    func legacySettingsDecodeDefaultWebDAVSync() throws {
        let json = Data("{\"theme\":\"mist-blue\"}".utf8)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(decoded.theme == .mistBlue)
        #expect(decoded.webDAVSync.enabled == false)
        #expect(decoded.webDAVSync.remotePath == "Meow")
        #expect(decoded.webDAVSync.enabledModules == Set(WebDAVSyncModule.allCases))
    }

    @Test("WebDAVCredentialStore saves, reads, and deletes password")
    func credentialStoreLifecycle() throws {
        let store = WebDAVCredentialStore(
            bundleIdentifier: "tech.lury.meow.test",
            client: MockWebDAVSecurityClient()
        )
        #expect(try store.password() == nil)
        try store.save(password: "r2-secret-pass")
        #expect(try store.password() == "r2-secret-pass")
        try store.save(password: "   ")
        #expect(try store.password() == nil)
    }

    @Test("Initial sync uploads selected modules without leaking AI API key, and fresh device pulls and preserves its own API key")
    func initialPushAndFreshDevicePullPreservesSecrets() async throws {
        let server = InMemoryWebDAVServer()
        let dirA = try makeTempDir()
        let dirB = try makeTempDir()
        defer {
            try? FileManager.default.removeItem(at: dirA)
            try? FileManager.default.removeItem(at: dirB)
        }

        let t1 = Date(timeIntervalSince1970: 1_700_000_000)
        let serviceA = WebDAVSyncService(
            credentialStore: MockWebDAVCredentialStore(),
            clientFactory: { _ in InMemoryWebDAVClient(server: server) },
            storageDirectory: dirA,
            now: { t1 }
        )

        var settingsA = AppSettings.default
        settingsA.theme = .mossInk
        settingsA.language = .chinese
        settingsA.ai.model = "claude-sonnet-4"
        settingsA.ai.apiKey = "sk-device-a-super-secret"
        settingsA.webDAVSync.enabled = true
        settingsA.webDAVSync.serverURL = "https://r2drive.example.com/dav"
        settingsA.webDAVSync.username = "panda"
        settingsA.webDAVSync.deviceID = "device-a"

        let summaryA = try await serviceA.sync(
            currentSettings: settingsA,
            mode: .merge,
            applyMergedSettings: { settingsA = $0 }
        )

        #expect(summaryA.pushedModules.count == WebDAVSyncModule.allCases.count)
        #expect(summaryA.pulledModules.isEmpty)
        #expect(settingsA.webDAVSync.lastSyncedAt == t1)

        // Verify AI API key is never uploaded to WebDAV.
        for (_, data) in server.allFiles() {
            let text = String(data: data, encoding: .utf8) ?? ""
            #expect(!text.contains("sk-device-a-super-secret"))
        }

        // Fresh Device B syncs with the same remote server.
        let t2 = Date(timeIntervalSince1970: 1_700_000_100)
        let serviceB = WebDAVSyncService(
            credentialStore: MockWebDAVCredentialStore(),
            clientFactory: { _ in InMemoryWebDAVClient(server: server) },
            storageDirectory: dirB,
            now: { t2 }
        )

        var settingsB = AppSettings.default
        settingsB.ai.apiKey = "sk-device-b-local-key"
        settingsB.webDAVSync.enabled = true
        settingsB.webDAVSync.serverURL = "https://r2drive.example.com/dav"
        settingsB.webDAVSync.username = "panda"
        settingsB.webDAVSync.deviceID = "device-b"

        let summaryB = try await serviceB.sync(
            currentSettings: settingsB,
            mode: .merge,
            applyMergedSettings: { settingsB = $0 }
        )

        #expect(summaryB.pulledModules.contains(.appearance))
        #expect(summaryB.pulledModules.contains(.ai))
        #expect(settingsB.theme == .mossInk)
        #expect(settingsB.language == .chinese)
        #expect(settingsB.ai.model == "claude-sonnet-4")
        #expect(settingsB.ai.apiKey == "sk-device-b-local-key")
        #expect(summaryB.backupURL != nil)
        if let backupURL = summaryB.backupURL {
            #expect(FileManager.default.fileExists(atPath: backupURL.path))
        }
    }

    @Test("Independent module edits on two devices merge without clobbering each other")
    func independentModuleEditsMergeCleanly() async throws {
        let server = InMemoryWebDAVServer()
        let dirA = try makeTempDir()
        let dirB = try makeTempDir()
        defer {
            try? FileManager.default.removeItem(at: dirA)
            try? FileManager.default.removeItem(at: dirB)
        }

        let clock = MutableClock(Date(timeIntervalSince1970: 1_700_000_000))
        let serviceA = WebDAVSyncService(
            credentialStore: MockWebDAVCredentialStore(),
            clientFactory: { _ in InMemoryWebDAVClient(server: server) },
            storageDirectory: dirA,
            now: { clock.now() }
        )
        let serviceB = WebDAVSyncService(
            credentialStore: MockWebDAVCredentialStore(),
            clientFactory: { _ in InMemoryWebDAVClient(server: server) },
            storageDirectory: dirB,
            now: { clock.now() }
        )

        var settingsA = AppSettings.default
        settingsA.webDAVSync.enabled = true
        settingsA.webDAVSync.serverURL = "https://r2drive.example.com/dav"
        settingsA.webDAVSync.deviceID = "device-a"

        var settingsB = AppSettings.default
        settingsB.webDAVSync.enabled = true
        settingsB.webDAVSync.serverURL = "https://r2drive.example.com/dav"
        settingsB.webDAVSync.deviceID = "device-b"

        // Baseline sync on both devices.
        _ = try await serviceA.sync(currentSettings: settingsA, mode: .merge) { settingsA = $0 }
        _ = try await serviceB.sync(currentSettings: settingsB, mode: .merge) { settingsB = $0 }

        // Device A edits appearance and pushes.
        clock.set(Date(timeIntervalSince1970: 1_700_000_060))
        settingsA.theme = .graphiteAmber
        serviceA.observeSettingsChange(
            settingsA,
            currentSettings: { settingsA },
            applyMergedSettings: { settingsA = $0 }
        )
        _ = try await serviceA.sync(currentSettings: settingsA, mode: .merge) { settingsA = $0 }

        // Device B edits hotkeys and merges.
        clock.set(Date(timeIntervalSince1970: 1_700_000_120))
        settingsB.hotkeyKeyCode = 36
        serviceB.observeSettingsChange(
            settingsB,
            currentSettings: { settingsB },
            applyMergedSettings: { settingsB = $0 }
        )
        let summaryB = try await serviceB.sync(currentSettings: settingsB, mode: .merge) { settingsB = $0 }

        #expect(summaryB.pulledModules == [.appearance])
        #expect(summaryB.pushedModules == [.hotkeys])
        #expect(settingsB.theme == .graphiteAmber)
        #expect(settingsB.hotkeyKeyCode == 36)

        // Device A merges again and receives Device B's hotkey change.
        clock.set(Date(timeIntervalSince1970: 1_700_000_180))
        let summaryA = try await serviceA.sync(currentSettings: settingsA, mode: .merge) { settingsA = $0 }
        #expect(summaryA.pulledModules == [.hotkeys])
        #expect(summaryA.pushedModules.isEmpty)
        #expect(settingsA.theme == .graphiteAmber)
        #expect(settingsA.hotkeyKeyCode == 36)
    }

    @Test("Force pull fails cleanly when remote manifest does not exist")
    func forcePullMissingManifestThrows() async throws {
        let server = InMemoryWebDAVServer()
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let service = WebDAVSyncService(
            credentialStore: MockWebDAVCredentialStore(),
            clientFactory: { _ in InMemoryWebDAVClient(server: server) },
            storageDirectory: dir
        )

        var settings = AppSettings.default
        settings.webDAVSync.enabled = true
        settings.webDAVSync.serverURL = "https://r2drive.example.com/dav"

        await #expect(throws: WebDAVSyncError.remoteManifestMissing) {
            _ = try await service.sync(currentSettings: settings, mode: .forcePull) { settings = $0 }
        }
    }
}
