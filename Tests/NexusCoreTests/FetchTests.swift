import XCTest
@testable import NexusCore

private final class StubProtocol: URLProtocol {
    static var replies: [(Int, String)] = []
    static var requests = 0
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        Self.requests += 1
        let (status, body) = Self.replies.isEmpty ? (500, "") : Self.replies.removeFirst()
        if status == 0 {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class FetchTests: XCTestCase {
    let url = URL(string: "https://feeds.example.com/calendar/secret-token-123.ics")!

    func fetch(_ replies: [(Int, String)]) async -> Result<String, Error> {
        StubProtocol.replies = replies
        StubProtocol.requests = 0
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        do { return .success(try await FeedFetcher.fetch(url, session: URLSession(configuration: configuration), retryDelay: 0.01)) }
        catch { return .failure(error) }
    }

    func testRetriesTemporaryFailures() async throws {
        let result = await fetch([(0, ""), (503, ""), (200, "BEGIN")])
        XCTAssertEqual(try result.get(), "BEGIN")
        XCTAssertEqual(StubProtocol.requests, 3)
    }

    func testRejectedAddressIsNotRetriedAndNeverAppearsInErrors() async {
        for replies in [[(404, "")], [(0, ""), (0, ""), (0, "")], [(500, ""), (500, ""), (500, "")]] {
            guard case .failure(let error) = await fetch(replies) else { return XCTFail("expected failure") }
            XCTAssertFalse(error.localizedDescription.contains("secret-token"))
            XCTAssertFalse(error.localizedDescription.contains("example.com"))
        }
        _ = await fetch([(404, "")])
        XCTAssertEqual(StubProtocol.requests, 1)
    }
}
