import Foundation
import Testing
@testable import InboxCore

@Suite struct TrackersTests {
    @Test func pixelsAndBeaconsGoPicturesStay() {
        let html = """
        <img src="https://cdn.shop.example/hero.jpg" width="600" height="300" style="border-width:0;line-height:1">
        <img src="https://shop.example/logo.png" style="display:block;max-width:100%">
        <img src="https://u123.ct.sendgrid.net/wf/open?upn=abc" alt="">
        <img src="https://news.example/o.gif?u=42" width="1" height="1">
        <img src="https://example.list-manage.com/track/open.php?u=1&id=2" />
        <img src="https://mail.example/i/abc" style="width:1px;height:1px">
        <img src="https://ads.example/x.gif" style="display: none">
        <img src="cid:logo@mail" width="1">
        <IMG SRC="https://shop.example/track/open?id=7">
        """
        let (out, removed) = Trackers.remove(from: html)
        #expect(removed == 7)
        #expect(out.contains("hero.jpg") && out.contains("logo.png"))
        #expect(!out.contains("sendgrid") && !out.contains("o.gif") && !out.contains("list-manage") && !out.contains("track/open"))
    }

    @Test func nothingToTakeOut() {
        let html = #"<p>Hi</p><img src="https://example.com/photo.jpg" width="100%">"#
        #expect(Trackers.remove(from: html) == (html, 0))
        // Real pictures on a mailing service's image host, and names that only look like a beacon.
        for keep in [#"<img src="https://cdn.mcauto-images-production.sendgrid.net/a/b.png">"#,
                     #"<img src="https://image.s7.exct.net/lib/hero.jpg">"#,
                     #"<img src="https://shop.example/img/pixel-art.png">"#,
                     #"<img src="https://shop.example/beacon-logo.png">"#] {
            #expect(Trackers.remove(from: keep).removed == 0, "\(keep)")
        }
    }

    @Test func noLookupsAhead() {
        let html = #"<link rel="dns-prefetch" href="//u-8f3a.tracker.example"><link rel=preconnect href="https://x.example"><link rel="stylesheet" href="https://x.example/a.css"><p>Hi</p>"#
        let out = Trackers.withoutPrefetch(html)
        #expect(!out.contains("dns-prefetch") && !out.contains("preconnect") && out.contains("stylesheet"))
        let doc = MailHTML.document(html, allowRemote: false)
        #expect(doc.contains("x-dns-prefetch-control") && !doc.contains("u-8f3a"))
    }

    @Test func documentKeepsTrackersOutWithImagesOn() {
        let doc = MailHTML.document(#"<img src="https://news.example/hero.jpg"><img src="https://x.example/p.gif" height="1" width="1">"#, allowRemote: true)
        #expect(doc.contains("hero.jpg") && !doc.contains("p.gif"))
    }
}
