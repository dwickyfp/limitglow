import Foundation
@testable import LimitGlowCore

actor MockHTTPClient: HTTPClient {
    struct RequestMetadata: Sendable, Equatable {
        let url: URL?
        let method: String?
        let hasAuthorization: Bool
    }

    enum StubError: Error {
        case transport
    }

    private let result: Result<HTTPResponse, Error>
    private var requests: [RequestMetadata] = []

    init(response: HTTPResponse) {
        result = .success(response)
    }

    init(error: Error) {
        result = .failure(error)
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        requests.append(RequestMetadata(
            url: request.url,
            method: request.httpMethod,
            hasAuthorization: request.value(forHTTPHeaderField: "Authorization") != nil
        ))
        return try result.get()
    }

    func capturedRequests() -> [RequestMetadata] {
        requests
    }
}
