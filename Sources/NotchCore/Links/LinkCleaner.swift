import Foundation

/// Strips tracking parameters from a single link. It cuts the text instead of rebuilding it from
/// URLComponents, so everything that stays is kept byte for byte.
public enum LinkCleaner {
    /// The link without its tracking parameters, or nil when there is nothing to change.
    public static func clean(_ text: String) -> String? {
        // Only spaces and line breaks are trimmed. A tab is left in and makes the link invalid.
        let trimmed = text.trimmingCharacters(in: CharacterSet(charactersIn: " ").union(.newlines))
        guard trimmed.count <= maxLength, !trimmed.contains(where: { $0.isWhitespace }) else { return nil }

        // The query ends at the first "#", and the fragment starts there.
        let head: Substring
        let fragment: Substring
        if let hash = trimmed.firstIndex(of: "#") {
            head = trimmed[..<hash]
            fragment = trimmed[hash...]
        } else {
            head = trimmed[...]
            fragment = ""
        }

        guard let questionMark = head.firstIndex(of: "?") else { return nil }
        let base = head[..<questionMark]
        let query = head[head.index(after: questionMark)...]

        guard let host = host(of: base) else { return nil }

        // A signed link breaks when it changes, so any signature parameter means leave it alone.
        let pieces = query.split(separator: "&", omittingEmptySubsequences: false)
        let names = pieces.map { $0.prefix(while: { $0 != "=" }).lowercased() }
        if names.contains(where: isSignature) { return nil }

        let removed = names.map { isTracking($0, host: host) }
        guard removed.contains(true) else { return nil }

        // Every separator in the query is "&", so joining the kept pieces leaves any "&&" the
        // original had, apart from the removed parts.
        let kept = zip(pieces, removed).filter { !$0.1 }.map { String($0.0) }.joined(separator: "&")
        let newQuery = kept.isEmpty ? "" : "?" + kept
        return String(base) + newQuery + String(fragment)
    }

    private static let maxLength = 4096

    /// Names removed on every host.
    private static let everywhere: Set<String> = [
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "msclkid", "yclid", "twclid",
        "ttclid", "igsh", "igshid", "mc_cid", "mc_eid", "_hsenc", "_hsmi", "mkt_tok", "vero_id",
        "oly_anon_id", "oly_enc_id", "srsltid",
    ]

    /// Names removed only on the listed hosts, and on their subdomains.
    private static let hostRules: [(hosts: [String], names: Set<String>)] = [
        (["youtube.com", "youtu.be"], ["si", "pp", "feature"]),
        (["open.spotify.com"], ["si"]),
        (["x.com", "twitter.com"], ["s", "t"]),
        (["tiktok.com"], ["_t", "_r", "is_from_webapp", "sender_device"]),
    ]

    /// The host of an http or https link with no user name or password, or nil.
    private static func host(of base: Substring) -> String? {
        guard let schemeEnd = base.range(of: "://") else { return nil }
        let scheme = base[..<schemeEnd.lowerBound].lowercased()
        guard scheme == "http" || scheme == "https" else { return nil }

        let authority = base[schemeEnd.upperBound...].prefix(while: { $0 != "/" })
        guard !authority.contains("@") else { return nil }

        let host: Substring
        if authority.hasPrefix("[") {
            guard let close = authority.firstIndex(of: "]") else { return nil }
            host = authority[...close]
        } else {
            host = authority.prefix(while: { $0 != ":" })
        }
        return host.isEmpty ? nil : host.lowercased()
    }

    /// A name that marks the link as signed. The name is compared without regard to case.
    private static func isSignature(_ name: String) -> Bool {
        name.contains("signature") || name == "sig" || name == "hmac"
    }

    /// Whether a parameter with this lowercased name is tracking on this host. The name is not
    /// percent-decoded, so an encoded name is kept.
    private static func isTracking(_ name: String, host: String) -> Bool {
        if name.hasPrefix("utm_") || everywhere.contains(name) { return true }
        return hostRules.contains { rule in
            rule.names.contains(name) && rule.hosts.contains { covers(host, $0) }
        }
    }

    /// True for the domain itself and its subdomains, never for a look-alike host.
    private static func covers(_ host: String, _ domain: String) -> Bool {
        host == domain || host.hasSuffix("." + domain)
    }
}
