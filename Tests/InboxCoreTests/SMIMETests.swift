import Foundation
import Testing
@testable import InboxCore

/// Made-up mails from a throwaway certificate for mara@studio.example (Fixtures/smime).
@Suite struct SMIMETests {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/smime")
    let signed = try! Data(contentsOf: folder.appendingPathComponent("signed.eml"))
    let encrypted = try! Data(contentsOf: folder.appendingPathComponent("encrypted.eml"))

    @Test func recognisesBoth() {
        #expect(SMIME.kind(of: signed) == .signed)
        #expect(SMIME.kind(of: encrypted) == .encrypted)
        #expect(SMIME.kind(of: Data("Content-Type: text/plain\r\n\r\nHi".utf8)) == nil)
    }

    @Test func signedPartIsExactlyWhatWasSigned() throws {
        let parts = try #require(SMIME.signedParts(of: signed))
        let expected = "Content-Type: text/plain; charset=utf-8\r\n\r\nHi Alex,\r\n\r\nThursday at 10 works for us.\r\n\r\nMara\r\n"
        #expect(String(decoding: parts.content, as: UTF8.self) == expected)
        // DER: a SEQUENCE.
        #expect(parts.signature.first == 0x30 && parts.signature.count > 500)
    }

    @Test func bodyReadsTextAndHidesTheSignatureFile() {
        let body = MIME.body(of: signed)
        #expect(body.text.contains("Thursday at 10"))
        #expect(body.attachments.isEmpty)
        #expect(body.smime == SMIME(kind: .signed))
        let sealed = MIME.body(of: encrypted)
        #expect(sealed.smime?.kind == .encrypted && sealed.attachments.isEmpty)
        #expect(SMIME.blob(of: encrypted)?.first == 0x30)
    }

    @Test func keptWithTheBody() throws {
        let db = try MailDB(path: ":memory:")
        let m = MessageSummary(accountID: "a", uid: 7, from: Address(name: "Mara", email: "mara@studio.example"), subject: "Studio visit", date: Date())
        var body = MIME.body(of: signed)
        body.smime?.check = .untrusted
        body.smime?.signer = "mara@studio.example"
        db.saveBody(body, for: m)
        #expect(db.body(of: m)?.smime == SMIME(kind: .signed, check: .untrusted, signer: "mara@studio.example"))
    }
}

#if os(macOS)
/// The Mac's check, on the made-up mails: the throwaway certificate is self-made, so it's never trusted.
@Suite struct SMIMECheckTests {
    let signed = try! Data(contentsOf: SMIMETests.folder.appendingPathComponent("signed.eml"))
    let encrypted = try! Data(contentsOf: SMIMETests.folder.appendingPathComponent("encrypted.eml"))

    @Test func signatureMatchesButCertificateIsntTrusted() {
        let body = SMIMECheck.body(of: signed, from: "mara@studio.example")
        #expect(body.smime == SMIME(kind: .signed, check: .untrusted, signer: "mara@studio.example"))
        #expect(body.text.contains("Thursday at 10"))
    }

    @Test func aChangedMailBreaksTheSignature() {
        let changed = Data(String(decoding: signed, as: UTF8.self).replacingOccurrences(of: "Thursday at 10", with: "Thursday at 11").utf8)
        #expect(SMIMECheck.body(of: changed, from: "mara@studio.example").smime?.check == .broken)
    }

    @Test func noCertificateHereToOpenIt() {
        let body = SMIMECheck.body(of: encrypted, from: "mara@studio.example")
        #expect(body.smime == SMIME(kind: .encrypted, check: .noKey))
    }
}
#endif
