import SwiftUI
import AppKit
import Contacts
import InboxCore

/// Sender pictures, each source off until you turn it on (Settings › Look):
/// photos from your Contacts, which never leave the Mac, and the icon of a
/// company's website, fetched once from that site and kept here.
@MainActor @Observable
final class Avatars {
    static let shared = Avatars()

    private var images: [String: NSImage] = [:]
    private var asked: Set<String> = []
    private let contacts = CNContactStore()

    static var useContacts: Bool { UserDefaults.standard.bool(forKey: "photosFromContacts") }
    static var useIcons: Bool { UserDefaults.standard.bool(forKey: "websiteIcons") }

    nonisolated static var iconFolder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Inbox/Icons", isDirectory: true)
    }

    func image(for email: String) -> NSImage? { images[email.lowercased()] }

    /// Looks once per address and session; the view redraws when it's found.
    func load(_ email: String) {
        let key = email.lowercased()
        guard !key.isEmpty, asked.insert(key).inserted else { return }
        if Self.useContacts, CNContactStore.authorizationStatus(for: .contacts) == .authorized,
           let photo = contactPhoto(key) { images[key] = photo; return }
        guard Self.useIcons, let site = SenderSite.of(key) else { return }
        Task {
            if let icon = await Self.siteIcon(site) { images[key] = icon }
        }
    }

    /// Settings changed: look again with the new choices.
    func reset() { images = [:]; asked = [] }

    private func contactPhoto(_ email: String) -> NSImage? {
        let keys = [CNContactThumbnailImageDataKey as CNKeyDescriptor]
        let found = try? contacts.unifiedContacts(matching: CNContact.predicateForContacts(matchingEmailAddress: email), keysToFetch: keys)
        return found?.lazy.compactMap { $0.thumbnailImageData.flatMap(NSImage.init(data:)) }.first
    }

    /// The site's own icon (SiteIcon: from the site itself, kept here).
    nonisolated static func siteIcon(_ site: String) async -> NSImage? {
        await SiteIcon.fetch(site, folder: iconFolder).flatMap(NSImage.init(data:))
    }
}

/// A sender's picture, or their initials when there's none (or it's off).
struct Avatar: View {
    @Environment(MailStore.self) private var store
    let person: Address
    var size: CGFloat = 34
    /// Which account, with several: its letter on the picture's corner, in the account's colour.
    var mark: String = ""
    var markColor: Color = .gray
    /// Choosing: the corner shows a tick box instead of the letter (nil: not choosing).
    var ticked: Bool? = nil

    @AppStorage("textScale") private var scale = 1.0

    var body: some View {
        let avatars = Avatars.shared
        Group {
            if let image = avatars.image(for: person.email) {
                // 8 % larger: a round logo's own rim (refurbed's) would peek out at the circle's four edges.
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                    .scaleEffect(1.08)
                    .frame(width: size, height: size)
                    .background(Color.white)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.08)))
            } else {
                Text(person.initials)
                    // Larger with Text size, as far as the circle allows.
                    .font(.system(size: min(size * 0.36 * scale, size * 0.5), weight: .semibold))
                    .foregroundStyle(Palette.muted)
                    .frame(width: size, height: size)
                    .background(Palette.wash, in: Circle())
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Group {
                if let ticked {
                    Image(systemName: "checkmark").font(.system(size: size * 0.24, weight: .heavy))
                        .foregroundStyle(.white).opacity(ticked ? 1 : 0)
                        .frame(width: size * 0.5, height: size * 0.5)
                        .background(ticked ? Color.accentColor : Palette.ground, in: Circle())
                        .overlay(Circle().strokeBorder(ticked ? Palette.ground : Palette.muted, lineWidth: 1.5))
                } else if !mark.isEmpty {
                    Text(mark).font(.system(size: size * 0.26, weight: .bold)).foregroundStyle(.white)
                        .frame(width: size * 0.42, height: size * 0.42)
                        .background(markColor, in: Circle())
                        .overlay(Circle().stroke(Palette.ground, lineWidth: 1.5))
                }
            }
            .offset(x: 2, y: 2)
            .animation(.snappy(duration: 0.18), value: ticked)
        }
        .accessibilityHidden(true)
        .onAppear { avatars.load(person.email) }
    }
}
