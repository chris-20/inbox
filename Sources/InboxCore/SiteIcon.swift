import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A company's own icon for its senders (PayPal, Preply): the largest of apple-touch-icon, the icons
/// its home page names and favicon.ico, on the site and its www., straight from the site, no cookies,
/// no third party. Kept as PNG in a folder. A miss is remembered for 30 days, but only when every
/// site answered (a timeout tries again next time); ".miss2": older misses predate these rules.
/// On the Mac and the iPhone.
public enum SiteIcon {
    /// Big enough to stop looking: sharp in the largest circle Inbox draws.
    static let sharp = 120

    public static func fetch(_ site: String, folder: URL) async -> Data? {
        let fm = FileManager.default
        let file = folder.appendingPathComponent(site + ".png"), miss = folder.appendingPathComponent(site + ".miss2")
        if let data = try? Data(contentsOf: file) { return data }
        if let date = (try? fm.attributesOfItem(atPath: miss.path))?[.modificationDate] as? Date, date > Date().addingTimeInterval(-30 * 86_400) { return nil }
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)

        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 6
        config.httpAdditionalHeaders = ["User-Agent": "Inbox"]
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        // No answer at all (a timeout, no network): not a miss to remember.
        var unanswered = false
        func get(_ url: URL, limit: Int = 300_000) async -> (Data, URL)? {
            guard let (data, response) = try? await session.data(from: url) else { unanswered = true; return nil }
            guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < limit,
                  let final = response.url, final.scheme == "https" else { return nil }
            return (data, final)
        }
        var best: (png: Data, width: Int)?
        /// Keeps the largest so far; true once it's sharp enough to stop.
        func consider(_ url: URL?) async -> Bool {
            guard let url, let (data, _) = await get(url), let found = png(data) else { return false }
            if found.width > best?.width ?? 0 { best = found }
            return found.width >= sharp
        }
        search: for host in [site, "www." + site] {
            if await consider(URL(string: "https://\(host)/apple-touch-icon.png")) { break search }
            // The home page says where its icon is (PayPal's on paypalobjects.com, Upstash's under /icons).
            if let home = URL(string: "https://\(host)/"), let (html, base) = await get(home, limit: 3_000_000) {
                for link in links(in: String(decoding: html, as: UTF8.self), base: base) where await consider(link) { break search }
            }
            if await consider(URL(string: "https://\(host)/favicon.ico")) { break search }
            // LinkedIn answers on www. only; with a good one already, www. adds nothing.
            if (best?.width ?? 0) >= 64 { break }
        }
        if let best {
            try? best.png.write(to: file)
            return best.png
        }
        if !unanswered { fm.createFile(atPath: miss.path, contents: nil) }
        return nil
    }

    private static let linkTag = try! NSRegularExpression(pattern: #"<link\b[^>]*>"#, options: .caseInsensitive)

    /// The icons a page names in its <link> tags, best first: apple-touch-icon, then icon, larger first. HTTPS only.
    static func links(in html: String, base: URL) -> [URL] {
        let ns = html as NSString
        var found: [(url: URL, touch: Bool, size: Int)] = []
        for m in linkTag.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let tag = ns.substring(with: m.range)
            guard let rel = attribute("rel", in: tag)?.lowercased(), rel.contains("icon"), !rel.contains("mask"),
                  let href = attribute("href", in: tag), let url = URL(string: HTMLText.decode(href), relativeTo: base)?.absoluteURL,
                  url.scheme == "https" else { continue }
            let size = attribute("sizes", in: tag).flatMap { Int($0.lowercased().split(separator: "x").first ?? "") } ?? 0
            found.append((url, rel.contains("apple-touch-icon"), size))
        }
        return found.sorted { ($0.touch ? 1 : 0, $0.size) > ($1.touch ? 1 : 0, $1.size) }.map(\.url)
    }

    static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = #"\b"# + name + #"\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#
        guard let m = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
            .firstMatch(in: tag, range: NSRange(location: 0, length: (tag as NSString).length)) else { return nil }
        for i in 1...3 where m.range(at: i).location != NSNotFound { return (tag as NSString).substring(with: m.range(at: i)) }
        return nil
    }

    /// The largest picture in the file as PNG with its width, if it's a real image at least 16 px wide.
    static func png(_ data: Data) -> (png: Data, width: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        let best = (0..<CGImageSourceGetCount(source)).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }.max { $0.width < $1.width }
        guard let image = best, image.width >= 16 else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? (out as Data, image.width) : nil
    }
}
