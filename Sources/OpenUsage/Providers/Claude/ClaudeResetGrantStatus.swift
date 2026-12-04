import Foundation

/// A typed read of the usage body's `cedar_ember` block (Anthropic's one-off usage-limit reset grants).
/// Both the Rate Limit Resets row and the claim read this one model.
struct ClaudeResetGrantStatus: Equatable, Sendable {
    struct Grant: Equatable, Sendable {
        var id: String
        var resetsLeft: Int
        var endsAt: Date?
        var clears: [String]
        /// Anthropic's own wording for the grant ("One full limit reset (November 2026)"); the popover
        /// names each reset with it. `nil` when the block doesn't send one.
        var label: String? = nil
    }

    var eligible: Bool
    var grants: [Grant]
    var nextGrantID: String?

    /// `nil` for a missing or `null` block (plans outside the program) and for a block with a malformed
    /// grant: like Claude Code, a block we can't fully read is rejected rather than half-trusted.
    static func parse(_ value: Any?) -> ClaudeResetGrantStatus? {
        guard let object = value as? [String: Any] else { return nil }
        var grants: [Grant] = []
        for entry in object["grants"] as? [Any] ?? [] {
            guard let grant = entry as? [String: Any],
                  let id = grant["id"] as? String, !id.isEmpty,
                  let left = ProviderParse.number(grant["resets_left"]), left.isFinite
            else {
                AppLog.warn(LogTag.plugin("claude"), "reset grants block has a malformed grant; ignoring the block")
                return nil
            }
            grants.append(Grant(
                id: id,
                resetsLeft: max(0, Int(left.rounded(.down))),
                endsAt: ClaudeUsageMapper.resetDate(grant["ends_at"]),
                clears: grant["clears"] as? [String] ?? [],
                label: (grant["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ))
        }
        let nextGrantID = (object["next_grant_id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return ClaudeResetGrantStatus(
            eligible: object["eligible"] as? Bool == true,
            grants: grants,
            nextGrantID: nextGrantID
        )
    }

    /// The grant a claim would spend: Anthropic names it in `next_grant_id`, and an ineligible account
    /// can't claim at all.
    var claimableGrantID: String? {
        guard eligible, let nextGrantID, grants.contains(where: { $0.id == nextGrantID && $0.resetsLeft > 0 }) else {
            return nil
        }
        return nextGrantID
    }

    /// The confirm card's line, built from what the next grant refills.
    var confirmDetail: String? {
        guard let id = claimableGrantID, let grant = grants.first(where: { $0.id == id }) else { return nil }
        let names = grant.clears.compactMap { window -> String? in
            switch window {
            case "five_hour": "session"
            case "seven_day": "weekly"
            default: nil
            }
        }
        guard !names.isEmpty else { return nil }
        return "Refills your \(names.joined(separator: " and ")) limits now. This can't be undone."
    }

    /// One name per reset the timeline lists, soonest first. Same rules as `line(now:)`'s expiries
    /// (eligible account, resets left, dated and not lapsed, one per reset), so each name matches a
    /// node; a grant Anthropic sent without a label simply has none.
    func creditNames(now: Date) -> [ResetCreditName] {
        guard eligible else { return [] }
        var names: [ResetCreditName] = []
        for grant in grants where grant.resetsLeft >= 1 {
            guard let endsAt = grant.endsAt, endsAt > now, let label = grant.label else { continue }
            names += Array(repeating: ResetCreditName(endsAt: endsAt, label: label), count: grant.resetsLeft)
        }
        // Equal deadlines keep the order Anthropic listed them in.
        return names.enumerated()
            .sorted { ($0.element.endsAt, $0.offset) < ($1.element.endsAt, $1.offset) }
            .map(\.element)
    }

    /// The grant a claim spends, named for the confirm card: Anthropic's `next_grant_id`, not the node
    /// that was clicked, so the card says what will actually be used.
    var claimTarget: ResetCreditName? {
        guard let id = claimableGrantID, let grant = grants.first(where: { $0.id == id }),
              let label = grant.label
        else { return nil }
        return ResetCreditName(endsAt: grant.endsAt ?? .distantFuture, label: label)
    }

    /// The row reads "N available" and each remaining reset's grant deadline rides along in
    /// `expiriesAt` for the resets popover; a grant with several resets left contributes one expiry per
    /// reset. Grants past their deadline or with none left are skipped, and an ineligible account reads
    /// "0 available". Paused grants still count: they are owned, just not usable this instant.
    func line(now: Date) -> MetricLine {
        var count = 0
        var expiries: [Date] = []
        if eligible {
            for grant in grants where grant.resetsLeft >= 1 {
                if let endsAt = grant.endsAt, endsAt <= now { continue }
                count += grant.resetsLeft
                if let endsAt = grant.endsAt { expiries += Array(repeating: endsAt, count: grant.resetsLeft) }
            }
        }
        return .values(
            label: "Rate Limit Resets",
            values: [MetricValue(number: Double(count), kind: .count, label: "available")],
            expiriesAt: expiries.sorted()
        )
    }
}
