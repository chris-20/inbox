import Foundation

/// A subscription or contract about to renew, end, or with a last day to cancel, read from a mail:
/// "renews on 12 January 2027", "cancel by 31 December", "date of termination", "verlängert sich am",
/// "Kündigungsfrist bis zum 30.11.". Worth a reminder a week before, while there's time to cancel.
public struct Renewal: Equatable, Sendable {
    public enum Kind: Sendable { case renews, ends, cancelBy }
    public var kind: Kind
    public var date: Date
    /// As written in the mail.
    public var text: String
}

extension Renewal {
    /// A week before, while there's time to cancel; today if that's already past.
    public func remindOn(now: Date = Date(), calendar: Calendar = .current) -> Date {
        let week = calendar.date(byAdding: .day, value: -7, to: date) ?? date
        return calendar.startOfDay(for: max(week, now))
    }
}

public enum Renewals {
    /// Words shortly before a date that make it a renewal, an end or the last day to cancel.
    static let cues: [(Renewal.Kind, NSRegularExpression)] = ([
        (.cancelBy, #"(cancel(l?ation)?|kündig\w*|widerruf\w*)\b[^.\n]{0,30}\b(by|before|until|no later than|bis|spätestens|zum)\b"#),
        (.cancelBy, #"(date of termination|termination date|notice period|cancellation deadline|kündigungsfrist|kündigungstermin|kündbar)"#),
        (.renews, #"(renews?\b|renewal|auto-?renew\w*|will be (charged|billed)|next (billing|payment|charge)|verlängert sich|verlängerung|nächste (abbuchung|zahlung|abrechnung)|wird [^.\n]{0,25}abgebucht)"#),
        (.ends, #"((subscription|plan|membership|contract|trial)[^.\n]{0,20}\b(ends|expires|will end)|vertragsende|laufzeitende|probezeitraum endet|abo endet|läuft [^.\n]{0,20}\bab\b|endet am)"#),
    ] as [(Renewal.Kind, String)]).map { ($0.0, try! NSRegularExpression(pattern: $0.1, options: .caseInsensitive)) }

    /// The first such date still ahead, or nil. Only the mail's own words, not its quoted history.
    public static func find(in text: String, now: Date = Date()) -> Renewal? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let clean = MailPreview.clean(text) as NSString
        let cut = DateFinder.quoteStart.firstMatch(in: clean as String, range: NSRange(location: 0, length: clean.length))?.range.location ?? clean.length
        let s = clean.substring(to: min(cut, 20_000)) as NSString
        let calendar = Calendar.current
        // The detector's dates (a span's end: "ends on 20 December" reads as now until then; day-first
        // when written with dots), and German month names it doesn't read.
        var dates: [(NSRange, Date)] = detector.matches(in: s as String, range: NSRange(location: 0, length: s.length)).compactMap { m in
            guard let d = m.date, DateFinder.hasDay(s.substring(with: m.range)) else { return nil }
            return (m.range, m.duration > 0 ? d.addingTimeInterval(m.duration) : DateFinder.dayFirst(s.substring(with: m.range), d, calendar: calendar))
        }
        for g in DateFinder.germanDates(in: s, now: now, calendar: calendar) where !dates.contains(where: { NSIntersectionRange($0.0, g.0).length > 0 }) {
            dates.append(g)
        }
        var best: Renewal?
        for (range, date) in dates where date > now {
            // The cue sits in the 90 characters before the date (or in the date's own words, "ends on"),
            // in the same sentence; a date's own dots don't end it.
            let from = max(0, range.location - 90)
            let before = s.substring(with: NSRange(location: from, length: range.location - from)) + s.substring(with: range)
            let sentence = before.replacingOccurrences(of: #"(\d)\.(?=\s?[\d\p{L}])"#, with: "$1", options: .regularExpression)
                .components(separatedBy: CharacterSet(charactersIn: ".!?\n")).last ?? before
            guard let kind = cues.first(where: { $0.1.firstMatch(in: sentence, range: NSRange(location: 0, length: (sentence as NSString).length)) != nil })?.0
            else { continue }
            if best == nil || date < best!.date { best = Renewal(kind: kind, date: date, text: s.substring(with: range)) }
        }
        return best
    }
}
