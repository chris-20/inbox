import Testing
import Foundation
@testable import InboxCore

@Suite struct LeaksTests {
    func mail(_ from: String, to: [String], _ day: Double, account: String = "a") -> MessageSummary {
        MessageSummary(accountID: account, uid: UInt32(day), from: Address(name: "", email: from),
                       to: to.map { Address(name: "", email: $0) }, subject: "", date: Date(timeIntervalSince1970: day * 86_400),
                       seen: true, flagged: false, messageID: "")
    }

    @Test func receivedAtPrefersTheAlias() {
        #expect(Leaks.receivedAt(mail("x@shop.com", to: ["quick-fox-12@icloud.com"], 1), me: "me@example.org") == "quick-fox-12@icloud.com")
        #expect(Leaks.receivedAt(mail("x@y.com", to: ["friend@gmail.com", "me@example.org"], 1), me: "ME@example.org") == "me@example.org")
        #expect(Leaks.receivedAt(mail("x@y.com", to: ["friend@gmail.com", "other@gmail.com"], 1), me: "me@example.org") == nil)
        #expect(Leaks.receivedAt(mail("x@y.com", to: ["shop@example.org"], 1), me: "me@example.org") == "shop@example.org")
    }

    @Test func sitesGroupServers() {
        #expect(Leaks.site("news@mail.shop.example.com") == "example.com")
        #expect(Leaks.site("a@mailer.shop.co.uk") == "shop.co.uk")
    }

    @Test func aliasWrittenToByAStrangerComesFirst() {
        let alias = "quick-fox-12@icloud.com"
        let all = [
            mail("orders@shop.com", to: [alias], 1), mail("news@mail.shop.com", to: [alias], 2),
            mail("win@prizes.biz", to: [alias], 30),
            mail("hi@friend.org", to: ["me@icloud.com"], 3), mail("ho@friend.org", to: ["me@icloud.com"], 4),
            mail("me@icloud.com", to: [alias], 5),        // your own mail isn't a sender
        ]
        let r = Leaks.report(all) { _ in "me@icloud.com" }
        #expect(r.first?.address == alias)
        #expect(r.first?.firstSite == "shop.com")
        #expect(r.first?.others == 1)
        #expect(r.first?.sites.map(\.site) == ["shop.com", "prizes.biz"])
        #expect(r.first?.sites.map(\.count) == [2, 1])
        #expect(r.first?.count == 3)
    }
}

@Suite struct SenderSiteTests {
    @Test func companiesYesMailProvidersNo() {
        #expect(SenderSite.of("noreply@github.com") == "github.com")
        #expect(SenderSite.of("news@mail.shop.co.uk") == "shop.co.uk")
        #expect(SenderSite.of("friend@gmail.com") == nil)
        #expect(SenderSite.of("friend@hotmail.de") == nil)
        #expect(SenderSite.of("alias@privaterelay.appleid.com") == nil)
        #expect(SenderSite.of("broken") == nil)
    }

    /// Hide My Email and Sign in with Apple: the icon of the sender the relay address spells.
    @Test func relayAddressesSpellTheirSender() {
        #expect(SenderSite.spelled("noreply_at_ebay_de_x7k2p9q4@icloud.com") == "noreply@ebay.de")
        #expect(SenderSite.spelled("info_at_jobagent_stepstone_de_5ldtvpd8ng_0@privaterelay.appleid.com") == "info@jobagent.stepstone.de")
        #expect(SenderSite.of("no-reply_at_revolut_com_ab12cd34@icloud.com") == "revolut.com")
        #expect(SenderSite.of("info_at_jobagent_stepstone_de_5ldtvpd8ng_0@privaterelay.appleid.com") == "stepstone.de")
        #expect(SenderSite.spelled("noreply@ebay.de") == nil)
        #expect(SenderSite.spelled("friend@icloud.com") == nil)
    }
}
