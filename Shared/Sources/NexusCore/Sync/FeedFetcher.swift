import Foundation
#if canImport(Android)
import Android
#elseif os(Windows)
import WinSDK
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum FeedFetcher {
    public static let maxBytes = 20_000_000

    /// Returns every address a host name resolves to.
    public typealias Resolver = @Sendable (String) -> [String]

    /// Accepts https and webcal addresses of public servers.
    public static func normalize(_ text: String) -> URL? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("webcal://") { s = "https://" + s.dropFirst("webcal://".count) }
        guard s.count <= 4096, let url = URL(string: s), isAllowed(url) else { return nil }
        return url
    }

    /// https on the standard port, no embedded password, and a host that isn't obviously internal.
    static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443, var host = url.host?.lowercased() else { return false }
        while host.hasSuffix(".") { host.removeLast() }
        if isAddress(host) { return !isInternalAddress(host) }
        return host.contains(".") && !["localhost", "local", "internal", "home.arpa"].contains {
            host == $0 || host.hasSuffix(".\($0)")
        }
    }

    static func isAddress(_ host: String) -> Bool { bytes(of: host) != nil }

    private static func bytes(of address: String) -> [UInt8]? {
        let plain = String(address.split(separator: "%").first ?? "")
        // inet_aton also accepts the short and hexadecimal spellings the network stack would accept.
        #if os(Windows)
        if !plain.contains(":"), let a = OldAddress.bytes(plain) { return a }
        #else
        var v4 = in_addr()
        if !plain.contains(":"), inet_aton(plain, &v4) != 0 { return withUnsafeBytes(of: v4) { Array($0) } }
        #endif
        var v6 = in6_addr()
        if inet_pton(AF_INET6, plain, &v6) == 1 { return withUnsafeBytes(of: v6) { Array($0) } }
        return nil
    }

    /// Loopback, private, link-local, carrier-grade NAT, multicast and reserved ranges.
    public static func isInternalAddress(_ address: String) -> Bool {
        guard let b = bytes(of: address) else { return true }
        func v4(_ a: [UInt8]) -> Bool {
            a[0] == 0 || a[0] == 10 || a[0] == 127 || a[0] >= 224
                || (a[0] == 100 && (64...127).contains(a[1])) || (a[0] == 169 && a[1] == 254)
                || (a[0] == 172 && (16...31).contains(a[1])) || (a[0] == 192 && a[1] == 168)
                || (a[0] == 192 && a[1] == 0 && a[2] == 0)
        }
        if b.count == 4 { return v4(b) }
        let zeroPrefix = b[0..<10].allSatisfy { $0 == 0 }
        if zeroPrefix && b[10] == 0xff && b[11] == 0xff { return v4(Array(b[12...])) }       // IPv4-mapped
        if b[0..<4].elementsEqual([0x00, 0x64, 0xff, 0x9b]) { return v4(Array(b[12...])) }  // NAT64
        if b[0..<12].allSatisfy({ $0 == 0 }) { return true }                                 // ::, ::1, IPv4-compatible
        return (b[0] & 0xfe) == 0xfc || (b[0] == 0xfe && (b[1] & 0x80) == 0x80) || b[0] == 0xff
    }

    public static let systemResolver: Resolver = { host in
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        var list: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &list) == 0 else { return [] }
        defer { freeaddrinfo(list) }
        var found: [String] = []
        var next = list
        while let entry = next {
            var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(entry.pointee.ai_addr, numericCast(entry.pointee.ai_addrlen), &name, numericCast(name.count), nil, 0, NI_NUMERICHOST) == 0 {
                found.append(String(cString: name))
            }
            next = entry.pointee.ai_next
        }
        return found
    }

    /// Whether a destination may be contacted. An unknown name is left to fail as a network error.
    static func permits(_ url: URL, resolve: Resolver) -> Bool {
        guard isAllowed(url), let host = url.host else { return false }
        if isAddress(host) { return true }   // Already checked by isAllowed.
        return !resolve(host).contains(where: isInternalAddress)
    }

    private static let refused = StoreError("That address points to a private or local network, so it was not contacted.")

    /// Downloads the feed, retrying temporary failures. Errors never contain the address.
    public static func fetch(_ url: URL, attempts: Int = 3, configuration: URLSessionConfiguration? = nil,
                             maxBytes: Int = FeedFetcher.maxBytes, retryDelay: TimeInterval = 2,
                             resolve: @escaping Resolver = FeedFetcher.systemResolver) async throws -> String {
        let configuration = configuration ?? URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 90
        var lastError = StoreError("The calendar feed could not be reached.")
        for attempt in 0..<max(1, attempts) {
            if attempt > 0 { try await Task.sleep(nanoseconds: UInt64(retryDelay * pow(2, Double(attempt - 1)) * 1e9)) }
            guard await Task.detached(operation: { permits(url, resolve: resolve) }).value else { throw refused }
            let download = Download(limit: maxBytes, resolve: resolve)
            let session = URLSession(configuration: configuration, delegate: download, delegateQueue: nil)
            defer { session.finishTasksAndInvalidate() }
            do {
                let (status, data) = try await download.run(url, in: session)
                guard status == 200 else {
                    lastError = StoreError(status == 401 || status == 403 || status == 404
                        ? "Schoology rejected the feed address (HTTP \(status)). Copy a fresh iCal link."
                        : "The calendar server returned HTTP \(status).")
                    if status >= 500 || status == 429 { continue }
                    throw lastError
                }
                guard let text = String(data: data, encoding: .utf8) else { throw StoreError("The feed was not readable text.") }
                return text
            } catch let error as StoreError {
                throw error
            } catch {
                lastError = StoreError("Network problem while loading the feed: \((error as? URLError)?.shortDescription ?? "unknown error").")
            }
        }
        throw lastError
    }

    /// Collects a response as it arrives, stopping at the limit and refusing unsafe redirects.
    private final class Download: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        private let limit: Int
        private let resolve: Resolver
        private var data = Data()
        private var status = 0
        private var redirects = 0
        private var failure: StoreError?
        private var continuation: CheckedContinuation<(Int, Data), Error>?

        init(limit: Int, resolve: @escaping Resolver) {
            self.limit = limit
            self.resolve = resolve
        }

        func run(_ url: URL, in session: URLSession) async throws -> (Int, Data) {
            try await withCheckedThrowingContinuation { continuation in
                // All delegate calls arrive on the session's serial queue after this.
                self.continuation = continuation
                session.dataTask(with: url).resume()
            }
        }

        private func stop(_ task: URLSessionTask, _ error: StoreError) {
            if failure == nil { failure = error }
            task.cancel()
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            redirects += 1
            guard redirects <= 5, let target = request.url, FeedFetcher.permits(target, resolve: resolve) else {
                failure = StoreError("The calendar server redirected somewhere unsafe, so the download was stopped.")
                completionHandler(nil)
                task.cancel()
                return
            }
            completionHandler(request)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if response.expectedContentLength > Int64(limit) {
                failure = StoreError("The feed is too large.")
                completionHandler(.cancel)
            } else {
                completionHandler(.allow)
            }
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data) {
            guard data.count + chunk.count <= limit else { return stop(dataTask, StoreError("The feed is too large.")) }
            data.append(chunk)
        }

        /// The name is resolved again by the system when connecting, so check what was actually reached.
        func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
            for transaction in metrics.transactionMetrics where !transaction.isProxyConnection {
                if let address = transaction.remoteAddress, FeedFetcher.isInternalAddress(address) { failure = FeedFetcher.refused }
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let failure { continuation?.resume(throwing: failure) }
            else if let error { continuation?.resume(throwing: error) }
            else { continuation?.resume(returning: (status, data)) }
            continuation = nil
        }
    }
}

private extension URLError {
    var shortDescription: String {
        switch code {
        case .notConnectedToInternet: return "no internet connection"
        case .timedOut: return "the request timed out"
        case .cannotFindHost, .dnsLookupFailed: return "the server name could not be found"
        case .secureConnectionFailed, .serverCertificateUntrusted: return "the secure connection failed"
        default: return "code \(code.rawValue)"
        }
    }
}
