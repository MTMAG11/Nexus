import Foundation

/// Before words go to the people who make Nexus, what looks like a key, a code, a sign-in or a private address is taken out. The same rules as
/// src/core/scrub.js of the extension and the service; Contracts/scrub-vectors.json holds all of them to one result.
public enum Scrub {
    private static let b32 = "[A-HJ-NP-Z2-9]"
    private static let rules: [(NSRegularExpression, String)] = [
        (#"NEXUS-[A-Z]{2,12}:[\w:+/=.-]*(?:\s+(?=[\w:+/=.-]{24,})[\w:+/=.-]+)*"#, "[code removed]", true), (#"\bnx1\.[\w.-]*"#, "[code removed]", true),
        ("(?<![A-Za-z0-9])(?:\(b32){4}[ \\t]*[-\\u2010-\\u2015][ \\t\\r\\n]*){3,}\(b32){1,4}(?![A-Za-z0-9])", "[code removed]", true), ("(?<![A-Za-z0-9])(?:\(b32){4}[\\s-]*){9,}\(b32){0,4}(?![A-Za-z0-9])", "[code removed]", true),
        (#"\b(?:webcal|https?)://[^\s/@]+:[^\s/@]+@\S*"#, "[address removed]", true), (#"\b(?:webcal|https?)://\S*(?:feed|token|ical|session|oauth|passw|secret|sig=|key=|code=|auth)\S*"#, "[address removed]", true),
        (#"\b(?:bearer|basic|receipt)\s+[\w+/=.-]{12,}"#, "[code removed]", true), (#"\bS?SESS[a-z0-9]{8,}(?:\s*=\s*\S+)?"#, "[code removed]", true), (#"\beyJ[\w-]{10,}[\w.-]*"#, "[code removed]", false),
        (#"\b((?:set-)?cookie|authorization)(\s*[:=]\s*)(?![\s\[]).+"#, "$1$2[removed]", true), (#"\b(password|passcode|passwort|passphrase|pwd|pin|secret|api[ _-]?key|token)(\s*[:=]\s*|\s+is\s+(?=\S*\d))(?![\s\[])\S+"#, "$1$2[removed]", true),
        (#"(?<![\w-])(?=[\w+/-]*\d)[\w+/-]{32,}={0,2}(?![\w-])"#, "[code removed]", false),
    ].map { (try! NSRegularExpression(pattern: $0.0, options: $0.2 ? .caseInsensitive : []), $0.1) }
    public static func clean(_ t: String) -> String { rules.reduce(t) { s, r in r.0.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: r.1) } }
}
