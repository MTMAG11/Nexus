import Foundation

public enum TextNormalize {
    /// Case, accent, punctuation and spacing insensitive form used for fallback matching.
    public static func key(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// The numeric Schoology material id in an assignment-like link.
    public static func schoologyID(in text: String?) -> String? {
        guard let text,
              let regex = try? NSRegularExpression(pattern: #"/(?:assignments?|assessments?|discussion/view|common-assessment-delivery/start)/(\d{4,})"#),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    /// Schoology numbers discussions apart from assignments and assessments, so the same number can name both.
    /// "d" for a discussion, "a" for the rest, nil when neither the address nor the kind says.
    public static func schoologySpace(url: String?, kind: String? = nil) -> String? {
        if url?.contains("/discussion/view/") == true || kind == "discussion" { return "d" }
        if schoologyID(in: url) != nil || kind == "assignment" || kind == "assessment" { return "a" }
        return nil
    }

    /// Returns the URL only if it is a plain web link: http(s), with a host, no embedded credentials.
    public static func webURL(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, text.count <= 2048,
              text.rangeOfCharacter(from: .controlCharacters.union(.whitespacesAndNewlines)) == nil,
              let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil else { return nil }
        return text
    }

    /// A link on schoology.com or one of its school subdomains, always returned as https.
    /// Schoology's own calendar feed writes these as http.
    public static func schoologyURL(_ text: String?) -> String? {
        guard let text = webURL(text), var parts = URLComponents(string: text), let host = parts.host?.lowercased(),
              host == "schoology.com" || host.hasSuffix(".schoology.com"), parts.port == nil else { return nil }
        parts.scheme = "https"
        return parts.string
    }

    private static let itemPath = #"^/(?:assignments?|assessments?|event|discussion/view|common-assessment-delivery/start)/\d{4,}"#

    /// Comparable form of a link that identifies one item. Nil for any other link, so that two
    /// assignments sharing a course page or a document are never treated as one.
    public static func canonicalURL(_ text: String?) -> String? {
        guard let text = webURL(text), var parts = URLComponents(string: text),
              parts.path.range(of: itemPath, options: .regularExpression) != nil else { return nil }
        parts.scheme = "https"
        parts.host = parts.host?.lowercased()
        parts.fragment = nil
        var path = parts.path
        while path.hasSuffix("/") { path.removeLast() }
        parts.path = path
        return parts.string
    }
}
