import Foundation
import Security

protocol WebDAVCredentialStoring: Sendable {
    func password() throws -> String?
    func save(password: String) throws
    func deletePassword() throws
}

protocol WebDAVSecurityClient: Sendable {
    func read(service: String, account: String) throws -> Data?
    func save(_ data: Data, service: String, account: String) throws
    func delete(service: String, account: String) throws
}

struct SystemWebDAVSecurityClient: WebDAVSecurityClient {
    func read(service: String, account: String) throws -> Data? {
        var query = baseQuery(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw WebDAVSyncError.credentialUnavailable }
        return result as? Data
    }

    func save(_ data: Data, service: String, account: String) throws {
        let query = baseQuery(service: service, account: account)
        let status = SecItemUpdate(
            query as CFDictionary,
            [
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked,
            ] as CFDictionary
        )
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
                throw WebDAVSyncError.credentialUnavailable
            }
        } else if status != errSecSuccess {
            throw WebDAVSyncError.credentialUnavailable
        }
    }

    func delete(service: String, account: String) throws {
        let status = SecItemDelete(baseQuery(service: service, account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw WebDAVSyncError.credentialUnavailable
        }
    }

    private func baseQuery(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }
}

struct WebDAVCredentialStore: WebDAVCredentialStoring {
    private let service: String
    private let account = "password"
    private let client: any WebDAVSecurityClient

    init(
        bundleIdentifier: String = Bundle.main.bundleIdentifier ?? "tech.lury.meow",
        client: any WebDAVSecurityClient = SystemWebDAVSecurityClient()
    ) {
        service = "\(bundleIdentifier).webdav-sync"
        self.client = client
    }

    func password() throws -> String? {
        guard let data = try client.read(service: service, account: account) else { return nil }
        guard let value = String(data: data, encoding: .utf8) else {
            throw WebDAVSyncError.credentialUnavailable
        }
        return value
    }

    func save(password: String) throws {
        let trimmed = password.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            try deletePassword()
            return
        }
        try client.save(Data(password.utf8), service: service, account: account)
    }

    func deletePassword() throws {
        try client.delete(service: service, account: account)
    }
}
