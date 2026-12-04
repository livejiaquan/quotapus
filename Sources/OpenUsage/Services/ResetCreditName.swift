import Foundation

/// What the resets popover calls one reset: Anthropic's own `label` for the grant it came from, in a
/// short form for the one-line timeline and whole for the confirm card, which has room for it. Claude
/// accounts can hold resets of different kinds that share an expiry ("Full reset", two "Fable reset"),
/// and the deadline alone doesn't tell them apart.
struct ResetCreditName: Equatable, Sendable {
    /// When the grant expires; how a name finds its node on the timeline.
    var endsAt: Date
    /// One-line name for the timeline, e.g. "Fable reset".
    var short: String
    /// Anthropic's wording as sent, e.g. "New model launch: one Fable reset for Max, Team Premium and …".
    var full: String

    init(endsAt: Date, label: String) {
        self.endsAt = endsAt
        self.full = label
        self.short = Self.shortName(from: label)
    }

    /// Display-only shortening, so a grant Anthropic words differently later still reads sensibly:
    /// drop a short lead-in before ": " ("New model launch: "), a trailing " for <Plan>…" audience, a
    /// trailing " at <number>…" condition and any "(…)" (the expiry already says when), then a leading
    /// "one"/"one more" and the word "limit". If nothing is left, the full label is shown instead.
    static func shortName(from label: String) -> String {
        var text = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if let colon = text.range(of: ": "), text.distance(from: text.startIndex, to: colon.lowerBound) <= 24 {
            text = String(text[colon.upperBound...])
        }
        let rules: [(pattern: String, options: String.CompareOptions)] = [
            (" for [A-Z].*$", [.regularExpression]),
            (" at \\d.*$", [.regularExpression]),
            ("\\s*\\([^)]*\\)", [.regularExpression]),
            ("^one( more)? ", [.regularExpression, .caseInsensitive]),
            ("\\blimit ", [.regularExpression, .caseInsensitive]),
        ]
        for rule in rules {
            text = text.replacingOccurrences(of: rule.pattern, with: "", options: rule.options)
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = text.first else { return label }
        return first.uppercased() + text.dropFirst()
    }

    /// Pairs each expiry, in the order the popover shows them, with the first unused name that ends at
    /// that same instant. Matching by instant (not position) means a stale list — a grant claimed or
    /// lapsed since the names were read — can leave a node unnamed but never mislabel one.
    static func align(_ names: [ResetCreditName], to expiries: [Date]) -> [ResetCreditName?] {
        var pending: [Date: [ResetCreditName]] = [:]
        for name in names { pending[name.endsAt, default: []].append(name) }
        return expiries.map { date in
            guard var queue = pending[date], !queue.isEmpty else { return nil }
            let name = queue.removeFirst()
            pending[date] = queue
            return name
        }
    }
}
