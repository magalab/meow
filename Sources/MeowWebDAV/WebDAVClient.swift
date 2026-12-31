import Foundation

public struct WebDAVConfiguration: Equatable, Sendable {
    public let baseURL: URL
    public let username: String
    public let password: String

    public init(baseURL: URL, username: String, password: String) {
        self.baseURL = baseURL
        self.username = username
        self.password = password
    }
}

public enum WebDAVError: LocalizedError, Equatable, Sendable {
    case invalidEndpoint
    case invalidPath
    case unauthorized
    case notFound
    case conflict
    case invalidResponse
    case httpStatus(Int, String)

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint:
            return "The WebDAV server URL must be a valid HTTP or HTTPS URL without query or fragment."
        case .invalidPath:
            return "The WebDAV remote path is invalid."
        case .unauthorized:
            return "WebDAV authentication failed. Check your username and password."
        case .notFound:
            return "The requested WebDAV resource was not found."
        case .conflict:
            return "WebDAV returned a conflict while updating the remote resource."
        case .invalidResponse:
            return "The WebDAV server returned an invalid HTTP response."
        case let .httpStatus(code, message):
            if message.isEmpty {
                return "WebDAV server returned HTTP \(code)."
            }
            return "WebDAV server returned HTTP \(code): \(message)"
        }
    }
}

public protocol WebDAVHTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

public struct URLSessionWebDAVTransport: WebDAVHTTPTransport {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}

public protocol WebDAVClientProtocol: Sendable {
    func testConnection() async throws
    func ensureDirectory(_ relativePath: String) async throws
    func get(_ relativePath: String) async throws -> Data?
    func put(_ data: Data, to relativePath: String, contentType: String) async throws
    func delete(_ relativePath: String) async throws
}

public struct WebDAVClient: WebDAVClientProtocol, Sendable {
    private let configuration: WebDAVConfiguration
    private let transport: any WebDAVHTTPTransport
    private let timeoutInterval: TimeInterval

    public init(
        configuration: WebDAVConfiguration,
        transport: any WebDAVHTTPTransport = URLSessionWebDAVTransport(),
        timeoutInterval: TimeInterval = 30
    ) throws {
        guard Self.isValidEndpoint(configuration.baseURL) else {
            throw WebDAVError.invalidEndpoint
        }
        self.configuration = configuration
        self.transport = transport
        self.timeoutInterval = timeoutInterval
    }

    public func testConnection() async throws {
        var request = makeRequest(url: normalizedBaseURL, method: "PROPFIND")
        request.setValue("0", forHTTPHeaderField: "Depth")
        let (data, response) = try await perform(request)
        switch response.statusCode {
        case 200, 204, 207:
            return
        case 401, 403:
            throw WebDAVError.unauthorized
        case 405:
            // Some lightweight WebDAV gateways reject PROPFIND on root; verify via OPTIONS.
            let optionsRequest = makeRequest(url: normalizedBaseURL, method: "OPTIONS")
            let (optionsData, optionsResponse) = try await perform(optionsRequest)
            switch optionsResponse.statusCode {
            case 200, 204:
                return
            case 401, 403:
                throw WebDAVError.unauthorized
            default:
                throw WebDAVError.httpStatus(optionsResponse.statusCode, Self.extractMessage(from: optionsData))
            }
        default:
            throw WebDAVError.httpStatus(response.statusCode, Self.extractMessage(from: data))
        }
    }

    public func ensureDirectory(_ relativePath: String) async throws {
        let components = try validatedPathComponents(relativePath)
        guard !components.isEmpty else { return }

        var currentComponents: [String] = []
        for component in components {
            currentComponents.append(component)
            let dirURL = buildURL(for: currentComponents, isDirectory: true)
            let request = makeRequest(url: dirURL, method: "MKCOL")
            let (data, response) = try await perform(request)
            switch response.statusCode {
            case 200, 201, 204, 301, 302, 405:
                // 405 Method Not Allowed is standard WebDAV when a collection already exists.
                continue
            case 401, 403:
                throw WebDAVError.unauthorized
            case 409:
                throw WebDAVError.conflict
            default:
                throw WebDAVError.httpStatus(response.statusCode, Self.extractMessage(from: data))
            }
        }
    }

    public func get(_ relativePath: String) async throws -> Data? {
        let components = try validatedPathComponents(relativePath)
        guard !components.isEmpty else { throw WebDAVError.invalidPath }
        let fileURL = buildURL(for: components, isDirectory: false)
        var request = makeRequest(url: fileURL, method: "GET")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await perform(request)
        switch response.statusCode {
        case 200:
            return data
        case 404:
            return nil
        case 401, 403:
            throw WebDAVError.unauthorized
        default:
            throw WebDAVError.httpStatus(response.statusCode, Self.extractMessage(from: data))
        }
    }

    public func put(
        _ data: Data,
        to relativePath: String,
        contentType: String = "application/json; charset=utf-8"
    ) async throws {
        let components = try validatedPathComponents(relativePath)
        guard !components.isEmpty else { throw WebDAVError.invalidPath }
        let fileURL = buildURL(for: components, isDirectory: false)
        var request = makeRequest(url: fileURL, method: "PUT")
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        let (responseData, response) = try await perform(request)
        switch response.statusCode {
        case 200, 201, 204:
            return
        case 401, 403:
            throw WebDAVError.unauthorized
        case 409, 412:
            throw WebDAVError.conflict
        default:
            throw WebDAVError.httpStatus(response.statusCode, Self.extractMessage(from: responseData))
        }
    }

    public func delete(_ relativePath: String) async throws {
        let components = try validatedPathComponents(relativePath)
        guard !components.isEmpty else { throw WebDAVError.invalidPath }
        let fileURL = buildURL(for: components, isDirectory: false)
        let request = makeRequest(url: fileURL, method: "DELETE")
        let (data, response) = try await perform(request)
        switch response.statusCode {
        case 200, 202, 204, 404:
            return
        case 401, 403:
            throw WebDAVError.unauthorized
        default:
            throw WebDAVError.httpStatus(response.statusCode, Self.extractMessage(from: data))
        }
    }

    // MARK: - Helpers

    private var normalizedBaseURL: URL {
        var components = URLComponents(url: configuration.baseURL, resolvingAgainstBaseURL: false)
        let path = components?.path ?? ""
        if !path.hasSuffix("/") {
            components?.path = path + "/"
        }
        return components?.url ?? configuration.baseURL
    }

    private func buildURL(for pathComponents: [String], isDirectory: Bool) -> URL {
        var url = normalizedBaseURL
        for (index, segment) in pathComponents.enumerated() {
            let isLast = index == pathComponents.count - 1
            url.appendPathComponent(segment, isDirectory: isDirectory && isLast)
        }
        return url
    }

    private func makeRequest(url: URL, method: String) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: timeoutInterval)
        request.httpMethod = method
        request.setValue("Meow/WebDAV", forHTTPHeaderField: "User-Agent")
        if !configuration.username.isEmpty || !configuration.password.isEmpty {
            let credentials = "\(configuration.username):\(configuration.password)"
            let encoded = Data(credentials.utf8).base64EncodedString()
            request.setValue("Basic \(encoded)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await transport.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw WebDAVError.invalidResponse
        }
        return (data, httpResponse)
    }

    private func validatedPathComponents(_ relativePath: String) throws -> [String] {
        let rawSegments = relativePath
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
        for segment in rawSegments {
            if segment == "." || segment == ".." {
                throw WebDAVError.invalidPath
            }
        }
        return rawSegments
    }

    private static func isValidEndpoint(_ url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty,
              components.query == nil,
              components.fragment == nil
        else {
            return false
        }
        return true
    }

    private static func extractMessage(from data: Data) -> String {
        guard let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty
        else {
            return ""
        }
        if text.count > 200 {
            return String(text.prefix(200))
        }
        return text
    }
}
