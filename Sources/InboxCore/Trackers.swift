import Foundation

/// What a mail's HTML would tell its sender, taken out before it's shown.
public enum Trackers {
    /// Open-tracking hosts of mailing services: an image from them reports the open and shows nothing.
    static let hosts = [
        // Only hosts that serve beacons, not the services' image hosts (sendgrid.net, mjt.lu, exct.net, hubspotemail.net
        // carry real pictures too: their open paths are caught below instead).
        "list-manage.com", "mandrillapp.com", "ct.sendgrid.net", "sparkpostmail.com",
        "track.customer.io", "trk.klaviyomail.com", "awstrack.me", "pstmrk.it", "eotrx.substackcdn.com",
        "track.hubspot.com", "sidekickopen", "mailtrack.io", "track.mixmax.com", "t.yesware.com",
        "r.superhuman.com", "mailfoogae.appspot.com", "getnotify.com", "bananatag.com", "cirrusinsight.com",
        "emltrk.com", "mailstat.us", "pixel.app.returnpath.net", "openedby.com", "sendibt", "mixpanel.com/track",
    ]
    /// Paths that are an open beacon whoever serves them.
    static let paths = try! NSRegularExpression(pattern:
        #"(?i)/(track/open|open\.php|open\.aspx|wf/open|e/o/|oo/[a-z0-9]|tracking/open|beacon(\.gif)?(\?|$)|pixel\.(gif|png)|pixel(\?|$)|o\.gif|imp\.gif)"#)

    private static let img = try! NSRegularExpression(pattern: #"(?is)<img\b[^>]*>"#)
    private static let tiny = try! NSRegularExpression(pattern:
        #"(?i)(?<![-\w])(width|height)\s*=\s*["']?\s*[0-2](px)?\s*["']?(\s|/|>|$)|(?<![-\w])(width|height|max-width|max-height)\s*:\s*[0-2](px)?\s*(;|"|'|!|$)|(?<![-\w])display\s*:\s*none|(?<![-\w])visibility\s*:\s*hidden|(?<![-\w])opacity\s*:\s*0(\.0+)?\s*(;|"|'|$)"#)
    private static let src = try! NSRegularExpression(pattern: #"(?i)\bsrc\s*=\s*["']?\s*([^"'\s>]+)"#)
    /// Hints that make the browser look up or contact a host before anything is shown.
    private static let prefetch = try! NSRegularExpression(pattern:
        #"(?is)<link\b[^>]*\brel\s*=\s*["']?\s*(dns-prefetch|preconnect|prefetch|preload|prerender|modulepreload)\b[^>]*>"#)

    /// The images that only report the open: 1×1 or hidden ones, and those from open-tracking hosts and paths.
    /// The rest stays. Returns the cleaned HTML and how many were taken out.
    public static func remove(from html: String) -> (html: String, removed: Int) {
        let ns = html as NSString
        var removed = 0
        var out = ""
        var last = 0
        for m in img.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let tag = ns.substring(with: m.range)
            guard isTracker(tag) else { continue }
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            last = m.range.location + m.range.length
            removed += 1
        }
        out += ns.substring(from: last)
        return (removed == 0 ? html : out, removed)
    }

    static func isTracker(_ tag: String) -> Bool {
        let range = NSRange(location: 0, length: (tag as NSString).length)
        if tiny.firstMatch(in: tag, range: range) != nil { return true }
        guard let m = src.firstMatch(in: tag, range: range) else { return false }
        let url = (tag as NSString).substring(with: m.range(at: 1)).lowercased()
        // Pictures inside the mail itself are never a beacon.
        if url.hasPrefix("cid:") || url.hasPrefix("data:") { return false }
        if hosts.contains(where: { url.contains($0) }) { return true }
        return paths.firstMatch(in: url, range: NSRange(location: 0, length: (url as NSString).length)) != nil
    }

    /// `<link rel=dns-prefetch|preconnect|…>` out: they'd look up a host (often a unique one per reader) even with images off.
    public static func withoutPrefetch(_ html: String) -> String {
        prefetch.stringByReplacingMatches(in: html, range: NSRange(location: 0, length: (html as NSString).length), withTemplate: "")
    }
}
