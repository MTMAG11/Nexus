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

    /// Returns the URL only if it is a plain web link.
    public static func webURL(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
              let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.host != nil else { return nil }
        return text
    }

    /// Comparable form of an item link. Nil for links too generic to identify one item.
    public static func canonicalURL(_ text: String?) -> String? {
        guard let text = webURL(text), var parts = URLComponents(string: text) else { return nil }
        parts.scheme = "https"
        parts.host = parts.host?.lowercased()
        parts.fragment = nil
        var path = parts.path
        while path.hasSuffix("/") { path.removeLast() }
        parts.path = path
        guard path.range(of: #"\d{4,}"#, options: .regularExpression) != nil else { return nil }
        return parts.string
    }
}
