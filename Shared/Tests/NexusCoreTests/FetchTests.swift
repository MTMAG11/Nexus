import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import NexusCore

private final class StubProtocol: URLProtocol {
    enum Reply { case page(Int, String), offline, redirect(String) }
    static var replies: [Reply] = []
    static var requested: [URL] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        Self.requested.append(request.url!)
        switch Self.replies.isEmpty ? .page(500, "") : Self.replies.removeFirst() {
        case .offline:
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
        case .redirect(let target):
            let response = HTTPURLResponse(url: request.url!, statusCode: 302, httpVersion: nil, headerFields: ["Location": target])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: URL(string: target)!), redirectResponse: response)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        case .page(let status, let body):
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}

final class FetchTests: XCTestCase {
    let url = URL(string: "https://feeds.example.com/calendar/secret-token-123.ics")!

    private func fetch(_ replies: [StubProtocol.Reply], limit: Int = 1000,
                       resolve: @escaping FeedFetcher.Resolver = { _ in ["93.184.216.34"] }) async -> Result<String, Error> {
        StubProtocol.replies = replies
        StubProtocol.requested = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        do {
            return .success(try await FeedFetcher.fetch(url, configuration: configuration, maxBytes: limit,
                                                        retryDelay: 0.01, resolve: resolve))
        } catch { return .failure(error) }
    }

    func testRetriesTemporaryFailures() async throws {
        let result = await fetch([.offline, .page(503, ""), .page(200, "BEGIN")])
        XCTAssertEqual(try result.get(), "BEGIN")
        XCTAssertEqual(StubProtocol.requested.count, 3)
    }

    func testRejectedAddressIsNotRetriedAndNeverAppearsInErrors() async {
        var all: [[StubProtocol.Reply]] = [[.page(404, "")], [.offline, .offline, .offline]]
        #if !canImport(FoundationNetworking)
        all.append([.redirect("https://127.0.0.1/x")])
        #endif
        for replies in all {
            guard case .failure(let error) = await fetch(replies) else { return XCTFail("expected failure") }
            XCTAssertFalse(error.localizedDescription.contains("secret-token"))
            XCTAssertFalse(error.localizedDescription.contains("example.com"))
        }
        _ = await fetch([.page(404, "")])
        XCTAssertEqual(StubProtocol.requested.count, 1)
    }

    func testOversizedResponseIsStopped() async {
        guard case .failure(let error) = await fetch([.page(200, String(repeating: "x", count: 5000))]) else {
            return XCTFail("expected failure")
        }
        XCTAssertTrue(error.localizedDescription.contains("too large"))
    }

    func testRedirectsAreValidated() async throws {
        #if canImport(FoundationNetworking)
        throw XCTSkip("The stand-in server of these tests cannot redirect with the open Foundation; testThroughAServer asks a real one.")
        #else
        let safe = await fetch([.redirect("https://other.example.com/a.ics"), .page(200, "OK")])
        XCTAssertEqual(try safe.get(), "OK")
        for target in ["http://other.example.com/a.ics", "https://127.0.0.1/a", "https://192.168.1.1/a", "https://localhost/a"] {
            guard case .failure = await fetch([.redirect(target), .page(200, "SECRET")]) else { return XCTFail(target) }
            XCTAssertEqual(StubProtocol.requested.count, 1, target)
        }
        #endif
    }

    func testNamesThatResolveInwardsAreRefusedBeforeConnecting() async {
        guard case .failure = await fetch([.page(200, "x")], resolve: { _ in ["93.184.216.34", "10.0.0.5"] }) else {
            return XCTFail("expected failure")
        }
        XCTAssertTrue(StubProtocol.requested.isEmpty)
    }

    func testAddressRules() {
        for bad in ["http://a.example.com/x", "https://localhost/x", "https://printer.local/x", "https://router/x",
                    "https://127.0.0.1/x", "https://127.1/x", "https://2130706433/x", "https://0x7f.0.0.1/x",
                    "https://10.1.2.3/x", "https://172.20.0.1/x", "https://169.254.169.254/x", "https://100.64.0.1/x",
                    "https://[::1]/x", "https://[fe80::1]/x", "https://[fd00::1]/x", "https://[::ffff:192.168.0.1]/x",
                    "https://user:pass@a.example.com/x", "https://a.example.com:8443/x", "file:///etc/passwd", "ftp://a.example.com/x"] {
            XCTAssertNil(FeedFetcher.normalize(bad), bad)
        }
        for good in ["https://school.schoology.com/calendar/x.ics", "webcal://lms.school.edu/feed", "https://93.184.216.34/x"] {
            XCTAssertNotNil(FeedFetcher.normalize(good), good)
        }
    }
}
