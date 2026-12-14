import Foundation

/// The two lines of a mail's text the list shows under its subject: what's new in it, not the
/// quote of the mail it answers, the signature or the blank lines.
public enum MailPreview {
    /// Characters that print nothing: newsletters pad their preview line with them.
    static let invisible: Set<Unicode.Scalar> = ["\u{034F}", "\u{00AD}", "\u{061C}", "\u{180E}", "\u{200B}", "\u{200C}",
                                                  "\u{200D}", "\u{200E}", "\u{200F}", "\u{2060}", "\u{FEFF}"]

    /// A mail's text as people read it: entities some senders leave in their plain text
    /// (eBay's "&#847;&zwnj;" padding) decoded, invisible padding gone, runs of spaces folded.
    public static func clean(_ text: String) -> String {
        // Invisible ones go before decoding: a zero-width joiner would fuse with the ";" before it.
        var raw = text.replacingOccurrences(of: #"&(zwnj|zwj|shy|lrm|rlm);"#, with: "", options: [.regularExpression, .caseInsensitive])
        raw.unicodeScalars.removeAll { invisible.contains($0) }
        var s = HTMLText.decode(raw)
        s.unicodeScalars.removeAll { invisible.contains($0) }
        return s.components(separatedBy: .newlines)
            .map { $0.split(whereSeparator: { $0 == " " || $0 == "\u{00A0}" || $0 == "\t" }).joined(separator: " ") }
            .joined(separator: "\n")
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func text(_ body: String, limit: Int = 200) -> String {
        var words: [String] = []
        var length = 0
        for raw in clean(body).components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            // A signature or the quoted mail below ends what's new.
            if line == "--" || line == "-- " { break }
            if line.hasPrefix("On "), line.hasSuffix("wrote:") { break }
            if line.hasPrefix("Am "), line.contains(" schrieb"), line.hasSuffix(":") { break }
            if line.isEmpty || line.hasPrefix(">") { continue }
            let folded = line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            words.append(folded)
            length += folded.count + 1
            if length > limit { break }
        }
        let joined = words.joined(separator: " ")
        return joined.count > limit ? String(joined.prefix(limit - 1)) + "…" : joined
    }
}
