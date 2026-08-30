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

    private enum Outcome {
        case response(HTTPResponse)
        case transportFailure
    }
    private let outcome: Outcome
    private var requests: [RequestMetadata] = []

    init(response: HTTPResponse) {
        outcome = .response(response)
    }

    init(transportFailure: Void = ()) {
        outcome = .transportFailure
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        requests.append(RequestMetadata(
            url: request.url,
            method: request.httpMethod,
            hasAuthorization: request.value(forHTTPHeaderField: "Authorization") != nil
        ))
        switch outcome {
        case let .response(response): return response
        case .transportFailure: throw StubError.transport
        }
    }

    func capturedRequests() -> [RequestMetadata] {
        requests
    }
}
