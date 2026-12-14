import Foundation

/// S/MIME: mail signed or encrypted with a certificate. Recognised here, on every device; checked and
/// opened on the Mac, whose Security framework has CMS (iOS doesn't offer it to apps).
public struct SMIME: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case signed, encrypted }
    public enum Check: String, Codable, Sendable {
        /// The signature matches the mail, and the certificate is trusted for this address.
        case valid
        /// The signature matches, but the certificate isn't one this Mac trusts (self-made, expired, another address).
        case untrusted
        /// The mail was changed after signing, or the signature is broken.
        case broken
        /// Encrypted, and no certificate on this Mac opens it.
        case noKey
    }

    public var kind: Kind
    /// nil: not checked (on the iPhone, or before the Mac looked).
    public var check: Check?
    /// The address in the signer's certificate.
    public var signer: String?
    /// Encrypted, and opened on this Mac.
    public var opened: Bool

    public init(kind: Kind, check: Check? = nil, signer: String? = nil, opened: Bool = false) {
        self.kind = kind; self.check = check; self.signer = signer; self.opened = opened
    }

    /// What kind of S/MIME the whole mail is, from its top Content-Type.
    public static func kind(of raw: Data) -> Kind? {
        let top = MIME.Part(raw)
        let type = top.contentType.lowercased()
        if type == "multipart/signed", (top.parameter("protocol", in: "content-type") ?? "").lowercased().contains("pkcs7-signature") {
            return .signed
        }
        if type == "application/pkcs7-mime" || type == "application/x-pkcs7-mime" {
            // "signed-data" in one blob reads like a signature; anything else is an envelope.
            return (top.parameter("smime-type", in: "content-type") ?? "").lowercased() == "signed-data" ? .signed : .encrypted
        }
        return nil
    }

    /// A multipart/signed mail's two halves, byte for byte: the signed part as sent (headers and all,
    /// the last line break before the boundary not included) and the signature, decoded.
    public static func signedParts(of raw: Data) -> (content: Data, signature: Data)? {
        let top = MIME.Part(raw)
        guard top.contentType.lowercased() == "multipart/signed", let boundary = top.parameter("boundary", in: "content-type") else { return nil }
        let delimiter = Data("--\(boundary)".utf8)
        let body = top.body
        guard let first = body.range(of: delimiter) else { return nil }
        // After the delimiter's own line break.
        var start = first.upperBound
        if body[start...].starts(with: Data("\r\n".utf8)) { start += 2 } else if body[start...].starts(with: Data("\n".utf8)) { start += 1 }
        guard let second = body.range(of: delimiter, in: start..<body.endIndex) else { return nil }
        var end = second.lowerBound
        // The line break before a delimiter belongs to the delimiter (RFC 2046).
        if end - 2 >= start, body[(end - 2)..<end] == Data("\r\n".utf8) { end -= 2 } else if end - 1 >= start, body[end - 1] == 0x0A { end -= 1 }
        let content = Data(body[start..<end])
        var sigStart = second.upperBound
        while sigStart < body.endIndex, body[sigStart] == 0x0D || body[sigStart] == 0x0A { sigStart += 1 }
        let sigEnd = body.range(of: delimiter, in: sigStart..<body.endIndex)?.lowerBound ?? body.endIndex
        let signaturePart = MIME.Part(Data(body[sigStart..<sigEnd]))
        let signature = signaturePart.decoded
        guard !signature.isEmpty else { return nil }
        return (content, signature)
    }

    /// An application/pkcs7-mime mail's blob, decoded: an envelope (or a signed-data) to hand to CMS.
    public static func blob(of raw: Data) -> Data? {
        let top = MIME.Part(raw)
        guard ["application/pkcs7-mime", "application/x-pkcs7-mime"].contains(top.contentType.lowercased()) else { return nil }
        let data = top.decoded
        return data.isEmpty ? nil : data
    }

    /// The signature's own file, not something to list as an attachment.
    static func isSignatureFile(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.hasSuffix(".p7s") || n == "smime.p7m"
    }
}
