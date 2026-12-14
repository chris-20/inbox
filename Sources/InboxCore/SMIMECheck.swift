#if os(macOS)
import Foundation
import Security

/// S/MIME checked and opened on the Mac, with the Security framework's CMS: a signature against the
/// mail and the sender's address, an envelope with the certificates in this Mac's keychain.
public enum SMIMECheck {
    /// The body as Inbox shows it: a signed mail's signature checked, an encrypted one opened when a
    /// certificate here can. `from`: the sender's address, which a trusted certificate must name.
    public static func body(of raw: Data, from: String?) -> MIME.Body {
        var body = MIME.body(of: raw)
        guard var smime = body.smime else { return body }
        switch smime.kind {
        case .signed:
            if let parts = SMIME.signedParts(of: raw) {
                let r = verify(signature: parts.signature, content: parts.content, from: from)
                smime.check = r.check; smime.signer = r.signer
            } else if let blob = SMIME.blob(of: raw), let opened = open(blob, from: from) {
                // Signed in one blob: the mail is inside it.
                var inner = MIME.body(of: opened.content)
                inner.auth = body.auth; inner.unsubscribe = body.unsubscribe
                inner.smime = SMIME(kind: .signed, check: opened.check, signer: opened.signer)
                return inner
            } else {
                smime.check = .broken
            }
        case .encrypted:
            guard let blob = SMIME.blob(of: raw), let opened = open(blob, from: from) else {
                smime.check = .noKey
                body.smime = smime
                return body
            }
            // What was sealed is a whole MIME entity, often signed itself.
            var inner = Self.body(of: opened.content, from: from)
            inner.auth = body.auth; inner.unsubscribe = body.unsubscribe
            inner.smime = SMIME(kind: .encrypted, check: inner.smime?.check, signer: inner.smime?.signer, opened: true)
            return inner
        }
        body.smime = smime
        return body
    }

    /// A detached signature (multipart/signed) against the part it signs.
    static func verify(signature: Data, content: Data, from: String?) -> (check: SMIME.Check, signer: String?) {
        guard let d = decoder(signature), CMSDecoderSetDetachedContent(d, content as CFData) == errSecSuccess,
              CMSDecoderFinalizeMessage(d) == errSecSuccess else { return (.broken, nil) }
        return signer(d, from: from)
    }

    /// An envelope opened, or a one-blob signature unwrapped: its content, and its signer when signed.
    /// The private key comes from this Mac's keychains (the identity that goes with the certificate).
    static func open(_ blob: Data, from: String?) -> (content: Data, check: SMIME.Check?, signer: String?)? {
        guard let d = decoder(blob) else { return nil }
        guard CMSDecoderFinalizeMessage(d) == errSecSuccess else { return nil }
        var content: CFData?
        guard CMSDecoderCopyContent(d, &content) == errSecSuccess, let data = content as Data?, !data.isEmpty else { return nil }
        var signers = 0
        CMSDecoderGetNumSigners(d, &signers)
        if signers == 0 { return (data, nil, nil) }
        let s = signer(d, from: from)
        return (data, s.check, s.signer)
    }

    private static func decoder(_ data: Data) -> CMSDecoder? {
        var dec: CMSDecoder?
        guard CMSDecoderCreate(&dec) == errSecSuccess, let d = dec else { return nil }
        let ok = data.withUnsafeBytes { CMSDecoderUpdateMessage(d, $0.baseAddress!, $0.count) }
        return ok == errSecSuccess ? d : nil
    }

    /// The first signer: valid only when the certificate is trusted for mail from `from`.
    private static func signer(_ d: CMSDecoder, from: String?) -> (check: SMIME.Check, signer: String?) {
        var cert: SecCertificate?
        CMSDecoderCopySignerCert(d, 0, &cert)
        var emails: CFArray?
        if let cert { SecCertificateCopyEmailAddresses(cert, &emails) }
        let signer = (emails as? [String])?.first
        var props: [CFString: Any] = [:]
        if let from, !from.isEmpty { props[kSecPolicyName] = from }
        guard let policy = SecPolicyCreateWithProperties(kSecPolicyAppleSMIME, props as CFDictionary) else { return (.broken, signer) }
        var status = CMSSignerStatus.unsigned
        var certResult: OSStatus = 0
        guard CMSDecoderCopySignerStatus(d, 0, policy, true, &status, nil, &certResult) == errSecSuccess else { return (.broken, signer) }
        switch status {
        case .valid: return (.valid, signer)
        case .invalidCert: return (.untrusted, signer)
        default: return (.broken, signer)
        }
    }
}
#endif
