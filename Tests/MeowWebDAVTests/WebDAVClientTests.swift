import Foundation
import Testing
@testable import MeowWebDAV

private final class MockWebDAVTransport: WebDAVHTTPTransport, @unchecked Sendable {
    struct RecordedRequest: Sendable {
        let method: String
        let url: String
        let headers: [String: String]
        let body: Data?
    }

    private let lock = NSLock()
    private var handler: @Sendable (URLRequest) throws -> (Data, Int)
    private(set) var recordedRequests: [RecordedRequest] = []

    init(handler: @escaping @Sendable (URLRequest) throws -> (Data, Int)) {
        self.handler = handler
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let recorded = RecordedRequest(
            method: request.httpMethod ?? "",
            url: request.url?.absoluteString ?? "",
            headers: request.allHTTPHeaderFields ?? [:],
            body: request.httpBody
        )
        lock.withLock {
            recordedRequests.append(recorded)
        }

        let (data, statusCode) = try handler(request)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://example.com")!,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        )!
        return (data, response)
    }
}

struct WebDAVClientTests {
    @Test("Rejects invalid endpoints with query, fragment, or non-HTTP scheme")
    func invalidEndpoints() throws {
        let invalidURLs = [
            URL(string: "ftp://example.com/dav")!,
            URL(string: "https://example.com/dav?token=1")!,
            URL(string: "https://example.com/dav#frag")!,
        ]
        for url in invalidURLs {
            #expect(throws: WebDAVError.invalidEndpoint) {
                _ = try WebDAVClient(configuration: WebDAVConfiguration(baseURL: url, username: "", password: ""))
            }
        }
    }

    @Test("Sends Basic Auth header and handles PROPFIND 207 on testConnection")
    func testConnectionBasicAuth() async throws {
        let transport = MockWebDAVTransport { _ in (Data(), 207) }
        let client = try WebDAVClient(
            configuration: WebDAVConfiguration(
                baseURL: URL(string: "https://r2drive.example.com/dav")!,
                username: "alice",
                password: "secret"
            ),
            transport: transport
        )

        try await client.testConnection()

        #expect(transport.recordedRequests.count == 1)
        let req = transport.recordedRequests[0]
        #expect(req.method == "PROPFIND")
        #expect(req.url == "https://r2drive.example.com/dav/")
        #expect(req.headers["Depth"] == "0")
        let expectedAuth = "Basic " + Data("alice:secret".utf8).base64EncodedString()
        #expect(req.headers["Authorization"] == expectedAuth)
    }

    @Test("Falls back to OPTIONS when PROPFIND returns 405")
    func testConnectionOptionsFallback() async throws {
        let transport = MockWebDAVTransport { req in
            if req.httpMethod == "PROPFIND" {
                return (Data(), 405)
            }
            return (Data(), 200)
        }
        let client = try WebDAVClient(
            configuration: WebDAVConfiguration(
                baseURL: URL(string: "https://r2drive.example.com/dav")!,
                username: "",
                password: ""
            ),
            transport: transport
        )

        try await client.testConnection()
        #expect(transport.recordedRequests.map(\.method) == ["PROPFIND", "OPTIONS"])
    }

    @Test("Throws unauthorized on 401")
    func unauthorizedError() async throws {
        let transport = MockWebDAVTransport { _ in (Data(), 401) }
        let client = try WebDAVClient(
            configuration: WebDAVConfiguration(
                baseURL: URL(string: "https://r2drive.example.com/dav")!,
                username: "alice",
                password: "wrong"
            ),
            transport: transport
        )

        await #expect(throws: WebDAVError.unauthorized) {
            try await client.testConnection()
        }
    }

    @Test("Creates nested directories top-down and tolerates 405 already-exists")
    func ensureNestedDirectories() async throws {
        let transport = MockWebDAVTransport { req in
            if req.url?.absoluteString.hasSuffix("/Meow/") == true {
                return (Data(), 405)
            }
            return (Data(), 201)
        }
        let client = try WebDAVClient(
            configuration: WebDAVConfiguration(
                baseURL: URL(string: "https://r2drive.example.com/dav")!,
                username: "",
                password: ""
            ),
            transport: transport
        )

        try await client.ensureDirectory("Meow/modules")
        #expect(transport.recordedRequests.map(\.method) == ["MKCOL", "MKCOL"])
        #expect(transport.recordedRequests.map(\.url) == [
            "https://r2drive.example.com/dav/Meow/",
            "https://r2drive.example.com/dav/Meow/modules/",
        ])
    }

    @Test("GET returns nil on 404 and data on 200")
    func getFoundAndNotFound() async throws {
        let payload = Data("{\"ok\":true}".utf8)
        let transport = MockWebDAVTransport { req in
            if req.url?.lastPathComponent == "missing.json" {
                return (Data(), 404)
            }
            return (payload, 200)
        }
        let client = try WebDAVClient(
            configuration: WebDAVConfiguration(
                baseURL: URL(string: "https://r2drive.example.com/dav")!,
                username: "",
                password: ""
            ),
            transport: transport
        )

        let missing = try await client.get("Meow/missing.json")
        #expect(missing == nil)

        let found = try await client.get("Meow/manifest.json")
        #expect(found == payload)
    }

    @Test("Rejects path traversal segments")
    func rejectsPathTraversal() async throws {
        let transport = MockWebDAVTransport { _ in (Data(), 200) }
        let client = try WebDAVClient(
            configuration: WebDAVConfiguration(
                baseURL: URL(string: "https://r2drive.example.com/dav")!,
                username: "",
                password: ""
            ),
            transport: transport
        )

        await #expect(throws: WebDAVError.invalidPath) {
            _ = try await client.get("../secret.json")
        }
    }
}
