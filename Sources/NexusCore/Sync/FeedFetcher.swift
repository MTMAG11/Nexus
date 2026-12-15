import Foundation

public enum FeedFetcher {
    /// Accepts https and webcal addresses.
    public static func normalize(_ text: String) -> URL? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("webcal://") { s = "https://" + s.dropFirst("webcal://".count) }
        guard let url = URL(string: s), url.scheme?.lowercased() == "https", url.host != nil else { return nil }
        return url
    }

    /// Downloads the feed, retrying temporary failures. Errors never contain the address.
    public static func fetch(_ url: URL, attempts: Int = 3, session: URLSession? = nil,
                             retryDelay: TimeInterval = 2) async throws -> String {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        let session = session ?? URLSession(configuration: configuration)
        var lastError = StoreError("The calendar feed could not be reached.")
        for attempt in 0..<max(1, attempts) {
            if attempt > 0 { try await Task.sleep(nanoseconds: UInt64(retryDelay * pow(2, Double(attempt - 1)) * 1e9)) }
            do {
                let (bytes, response) = try await session.data(from: url)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status == 200 else {
                    lastError = StoreError(status == 401 || status == 403 || status == 404
                        ? "Schoology rejected the feed address (HTTP \(status)). Copy a fresh iCal link."
                        : "The calendar server returned HTTP \(status).")
                    if status >= 500 || status == 429 { continue }
                    throw lastError
                }
                guard bytes.count < 20_000_000, let text = String(data: bytes, encoding: .utf8) else {
                    throw StoreError("The feed was not readable text.")
                }
                return text
            } catch let error as StoreError {
                throw error
            } catch {
                lastError = StoreError("Network problem while loading the feed: \((error as? URLError)?.shortDescription ?? "unknown error").")
            }
        }
        throw lastError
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
