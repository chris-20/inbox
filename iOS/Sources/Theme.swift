import SwiftUI
import UIKit
import InboxCore
import Contacts

/// The blueprints' palette (i1–i14): greyscale, green the one accent, for verified, codes
/// and "on". Each colour has its light and dark value.
enum Ink {
    static let ground = Color(light: 0xFFFFFF, dark: 0x000000)
    static let frame = Color(light: 0xF3F3F3, dark: 0x000000)
    static let ink = Color(light: 0x171717, dark: 0xEDEDED)
    static let onInk = Color(light: 0xFFFFFF, dark: 0x171717)
    static let body = Color(light: 0x4A4A4A, dark: 0xBDBDBD)
    static let muted = Color(light: 0x6B6B6B, dark: 0x949494)
    static let hairline = Color(light: 0xEFEFEF, dark: 0x1F1F1F)
    static let chip = Color(light: 0xEFEFEF, dark: 0x2D2D2D)
    static let card = Color(light: 0xF6F6F6, dark: 0x1C1C1C)
    static let safe = Color(light: 0x14803D, dark: 0x4ADE80)
    /// Swipe buttons carry white text in both modes, so they need a dark fill in both:
    /// ink would be white on white in dark mode.
    static let swipe = Color(light: 0x5C5C5C, dark: 0x636366)
    static let swipeGreen = Color(light: 0x14803D, dark: 0x15803D)
}


extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            let v = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
    }
}

/// A sender's initials on a round tile, or their photo from Contacts or their company's icon when those are on;
/// the account's mark on its corner when there are several.
struct Avatar: View {
    let initials: String
    /// The sender's address: their photo in Contacts, or their company's icon.
    var email: String? = nil
    var mark: String?
    /// The account's colour for its letter.
    var markColor: Color? = nil
    /// Choosing: the corner shows a tick box instead of the letter (nil: not choosing).
    var ticked: Bool? = nil
    var size: CGFloat = 40
    @AppStorage("photosFromContacts") private var fromContacts = false
    @AppStorage("websiteIcons") private var websiteIcons = false

    var body: some View {
        Text(initials)
            .font(.system(size: size * 0.35, weight: .semibold))
            .foregroundStyle(Ink.body)
            .frame(width: size, height: size)
            .background(Ink.chip, in: Circle())
            .overlay {
                if websiteIcons, let site = email.flatMap(SenderSite.of), let icon = SiteIcons.shared.images[site] {
                    // 8 % larger: a round logo's own rim (refurbed's) would peek out at the circle's four edges.
                    Image(uiImage: icon).resizable().scaledToFill().scaleEffect(1.08).frame(width: size, height: size)
                        .background(Color.white).clipShape(Circle())
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.08)))
                }
            }
            .overlay {
                // A photo you have of them in Contacts comes first; it never leaves the iPhone.
                if fromContacts, let email, let photo = ContactPhotos.shared.images[email.lowercased()] {
                    Image(uiImage: photo).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
                }
            }
            .onAppear { load() }
            .onChange(of: websiteIcons) { load() }
            .onChange(of: fromContacts) { load() }
            .overlay(alignment: .bottomTrailing) {
                if let ticked {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(.white).opacity(ticked ? 1 : 0)
                        .frame(width: 20, height: 20)
                        .background(ticked ? Color.green : Ink.ground, in: Circle())
                        .overlay(Circle().strokeBorder(ticked ? Ink.ground : Ink.muted, lineWidth: 1.5))
                        .offset(x: 3, y: 3)
                        .animation(.snappy(duration: 0.18), value: ticked)
                } else if let mark {
                    Text(mark)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(markColor == nil ? Ink.muted : .white)
                        .frame(width: 17, height: 17)
                        .background(markColor ?? Ink.chip, in: Circle())
                        .overlay(Circle().stroke(Ink.ground, lineWidth: 2))
                        .offset(x: 3, y: 3)
                }
            }
            .accessibilityHidden(true)
    }

    private func load() {
        if websiteIcons, let site = email.flatMap(SenderSite.of) { SiteIcons.shared.load(site) }
        if fromContacts, let email { ContactPhotos.shared.load(email) }
    }
}

/// Photos of the people who write, from Contacts on this iPhone (Settings › Sender pictures):
/// looked up once per address, kept in memory, never sent anywhere.
@MainActor @Observable
final class ContactPhotos {
    static let shared = ContactPhotos()
    private(set) var images: [String: UIImage] = [:]
    @ObservationIgnored private var asked: Set<String> = []

    func load(_ email: String) {
        let key = email.lowercased()
        guard CNContactStore.authorizationStatus(for: .contacts) == .authorized, asked.insert(key).inserted else { return }
        Task.detached(priority: .utility) {
            let keys = [CNContactThumbnailImageDataKey as CNKeyDescriptor]
            let found = try? CNContactStore().unifiedContacts(matching: CNContact.predicateForContacts(matchingEmailAddress: key), keysToFetch: keys)
            guard let data = found?.lazy.compactMap(\.thumbnailImageData).first, let image = UIImage(data: data) else { return }
            await MainActor.run { ContactPhotos.shared.images[key] = image }
        }
    }

    /// Asks for Contacts the first time the switch goes on; off again if the answer is no.
    static func allow() async -> Bool {
        if CNContactStore.authorizationStatus(for: .contacts) == .authorized { return true }
        return (try? await CNContactStore().requestAccess(for: .contacts)) ?? false
    }

    /// Settings changed: look again.
    func reset() { images = [:]; asked = [] }
}

/// Companies' own icons (SiteIcon), fetched once per site and kept in Caches; the view redraws when one comes.
@MainActor @Observable
final class SiteIcons {
    static let shared = SiteIcons()
    private(set) var images: [String: UIImage] = [:]
    @ObservationIgnored private var asked: Set<String> = []
    static let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Icons", isDirectory: true)

    func load(_ site: String) {
        guard asked.insert(site).inserted else { return }
        Task {
            if let data = await SiteIcon.fetch(site, folder: Self.folder), let image = UIImage(data: data) { images[site] = image }
        }
    }
}

/// The black capsule: the one main action on a screen.
struct PrimaryButton: View {
    let title: String
    var height: CGFloat = 50
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Ink.onInk)
                .frame(maxWidth: .infinity).frame(height: height)
                .background(Ink.ink, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
