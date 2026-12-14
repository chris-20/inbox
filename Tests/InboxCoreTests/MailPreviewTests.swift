import Testing
@testable import InboxCore

@Suite struct MailPreviewTests {
    @Test func newTextOnlyFolded() {
        let body = """
        Hi!

        Thursday at 10   works for us.
        See you there.
        --
        Mara
        """
        #expect(MailPreview.text(body) == "Hi! Thursday at 10 works for us. See you there.")
    }

    @Test func paddingAndEntitiesAreGone() {
        let ebay = "Weitere Informationen liegen bei.\n\n&#847;&zwnj; &#847;&zwnj; &#847;&zwnj;\u{200B}\nIhre Bestellung &amp; Versand"
        #expect(MailPreview.text(ebay) == "Weitere Informationen liegen bei. Ihre Bestellung & Versand")
        #expect(MailPreview.clean("a\n\n\n\n&nbsp;b") == "a\n\nb")
        #expect(MailPreview.clean("&#847;\u{200C} &#847;\u{200C} Hallo") == "Hallo")
    }

    @Test func styleSheetsInTheTextAreGone() {
        #expect(MailPreview.text("Show up for your future self .tableClass { margin: 0px 0px; padding: 0 } Your lesson is at 10.")
                == "Show up for your future self Your lesson is at 10.")
        #expect(MailPreview.clean("Hi\n@media screen and (max-width:600px) { .col { width: 100% !important; } td { display: block; } }\nBye")
                == "Hi\n\nBye")
        #expect(MailPreview.clean("Lesson soon .tableClass { margin: 0px 0px") == "Lesson soon")
        #expect(MailPreview.clean("Use {name} in templates.") == "Use {name} in templates.")
    }

    @Test func stopsAtTheQuote() {
        let body = "Perfect, thanks.\n\nOn Dec 6, 2026 at 10:09 PM, Mara wrote:\n> Thursday at 10?"
        #expect(MailPreview.text(body) == "Perfect, thanks.")
        #expect(MailPreview.text("Passt.\nAm 6. Dez. 2026 um 22:09 schrieb Mara:\n> Donnerstag?") == "Passt.")
    }

    @Test func longTextEndsWithAnEllipsis() {
        let text = MailPreview.text(String(repeating: "word ", count: 100), limit: 50)
        #expect(text.count == 50)
        #expect(text.hasSuffix("…"))
    }

    @Test func emptyStaysEmpty() {
        #expect(MailPreview.text("\n\n> only a quote\n") == "")
    }
}
