import XCTest
@testable import OpenUsage

/// What the resets popover calls each Claude reset: Anthropic's `label` for the grant, shortened for the
/// timeline and kept whole for the confirm card.
final class ResetCreditNameTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_790_000_000) // 2026-09-21

    // MARK: Shortening

    func testShortensTheRealLabels() {
        XCTAssertEqual(ResetCreditName.shortName(from: "One full limit reset (November 2026)"), "Full reset")
        XCTAssertEqual(
            ResetCreditName.shortName(
                from: "New model launch: one Fable reset for Max, Team Premium and Enterprise Premium"),
            "Fable reset"
        )
        XCTAssertEqual(
            ResetCreditName.shortName(from: "New model launch: one more Fable reset at 6 months' tenure"),
            "Fable reset"
        )
    }

    func testKeepsALongLeadInThatIsNotAPrefix() {
        // Only a short lead-in ("New model launch") is dropped; a long sentence with a colon is left alone.
        let label = "Anthropic is thanking long-time customers: one Sonnet reset"
        XCTAssertEqual(ResetCreditName.shortName(from: label), "Anthropic is thanking long-time customers: one Sonnet reset")
    }

    func testFallsBackToTheFullLabelWhenNothingIsLeft() {
        XCTAssertEqual(ResetCreditName.shortName(from: "(November 2026)"), "(November 2026)")
        XCTAssertEqual(ResetCreditName.shortName(from: "One"), "One")
    }

    func testAnUnknownFutureLabelStillReadsAsAReset() {
        XCTAssertEqual(ResetCreditName.shortName(from: "Holiday bonus: one reset for Pro and Max"), "Reset")
    }

    // MARK: Pairing names with the popover's timeline

    func testPairsNamesWithExpiriesByInstant() {
        let early = now.addingTimeInterval(86_400)
        let late = now.addingTimeInterval(86_400 * 100)
        let names = [
            ResetCreditName(endsAt: early, label: "One full limit reset (November 2026)"),
            ResetCreditName(endsAt: late, label: "New model launch: one Fable reset for Max"),
        ]
        let paired = ResetCreditName.align(names, to: [early, late])
        XCTAssertEqual(paired.map { $0?.short }, ["Full reset", "Fable reset"])
    }

    func testTwoResetsWithOneDeadlineEachKeepTheirOwnName() {
        let late = now.addingTimeInterval(86_400 * 100)
        let names = [
            ResetCreditName(endsAt: late, label: "New model launch: one Fable reset for Max"),
            ResetCreditName(endsAt: late, label: "New model launch: one more Fable reset at 6 months' tenure"),
        ]
        let paired = ResetCreditName.align(names, to: [late, late])
        XCTAssertEqual(paired.map { $0?.full }, [
            "New model launch: one Fable reset for Max",
            "New model launch: one more Fable reset at 6 months' tenure",
        ])
    }

    func testAnExpiryWithoutAMatchingNameGetsNone() {
        // A stale name list (a grant lapsed or was claimed since) must never label the wrong node.
        let early = now.addingTimeInterval(86_400)
        let late = now.addingTimeInterval(86_400 * 100)
        let names = [ResetCreditName(endsAt: early, label: "One full limit reset (November 2026)")]
        XCTAssertEqual(ResetCreditName.align(names, to: [early, late]).map { $0?.short }, ["Full reset", nil])
        XCTAssertEqual(ResetCreditName.align([], to: [early]).map { $0?.short }, [nil])
    }

    // MARK: The popover's nodes

    @MainActor
    func testTimelineEntriesCarryTheirNames() {
        let early = now.addingTimeInterval(86_400)
        let late = now.addingTimeInterval(86_400 * 100)
        let names = [
            ResetCreditName(endsAt: late, label: "New model launch: one Fable reset for Max"),
            ResetCreditName(endsAt: early, label: "One full limit reset (November 2026)"),
            ResetCreditName(endsAt: late, label: "New model launch: one more Fable reset at 6 months' tenure"),
        ]
        let entries = RateLimitResetsDetail.entries(from: [late, early, late], names: names, now: now)
        XCTAssertEqual(entries.map { $0.name?.short }, ["Full reset", "Fable reset", "Fable reset"])
        XCTAssertEqual(entries[1].name?.full, "New model launch: one Fable reset for Max")
        XCTAssertEqual(entries[2].name?.full, "New model launch: one more Fable reset at 6 months' tenure")
        XCTAssertTrue(entries[1].accessibilityLabel.contains("Fable reset"))
        // Two nodes with one deadline stay distinct, so hovering or confirming one can't touch the other.
        XCTAssertNotEqual(entries[1].key, entries[2].key)
    }

    @MainActor
    func testEntriesWithoutNamesAreUnchanged() throws {
        let entries = RateLimitResetsDetail.entries(from: [now.addingTimeInterval(86_400)], now: now)
        let entry = try XCTUnwrap(entries.first)
        XCTAssertNil(entry.name)
        XCTAssertTrue(entry.accessibilityLabel.hasPrefix("Reset 1, "))
    }

    // MARK: Reading the names from the usage body

    private func status(_ json: String) throws -> ClaudeResetGrantStatus {
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        return try XCTUnwrap(ClaudeResetGrantStatus.parse(object))
    }

    private let threeGrants = """
    { "eligible": true,
      "grants": [
        { "id": "full-reset-2611", "resets_left": 1, "ends_at": "2026-12-10T22:00:00+00:00",
          "label": "One full limit reset (November 2026)", "clears": ["five_hour", "seven_day"] },
        { "id": "launch-2610-fable", "resets_left": 1, "ends_at": "2027-03-09T07:59:00+00:00",
          "label": "New model launch: one Fable reset for Max, Team Premium and Enterprise Premium",
          "clears": ["five_hour"] },
        { "id": "launch-2610-fable-6mo", "resets_left": 1, "ends_at": "2027-03-09T07:59:00+00:00",
          "label": "New model launch: one more Fable reset at 6 months' tenure", "clears": ["five_hour"] }
      ],
      "next_grant_id": "launch-2610-fable" }
    """

    func testReadsOneNamePerAvailableReset() throws {
        let names = try status(threeGrants).creditNames(now: now)
        XCTAssertEqual(names.map(\.short), ["Full reset", "Fable reset", "Fable reset"])
        XCTAssertEqual(names.map(\.endsAt), names.map(\.endsAt).sorted())
    }

    func testNamesFollowTheSameResetsTheRowCounts() throws {
        // Spent, lapsed, and undated grants are not on the timeline, so they carry no name either.
        let names = try status("""
        { "eligible": true,
          "grants": [
            { "id": "spent", "resets_left": 0, "ends_at": "2027-01-01T00:00:00+00:00", "label": "Spent reset" },
            { "id": "lapsed", "resets_left": 1, "ends_at": "2026-09-01T00:00:00+00:00", "label": "Lapsed reset" },
            { "id": "undated", "resets_left": 1, "label": "Undated reset" },
            { "id": "two", "resets_left": 2, "ends_at": "2027-02-01T00:00:00+00:00", "label": "Two resets" },
            { "id": "unlabeled", "resets_left": 1, "ends_at": "2027-03-01T00:00:00+00:00" }
          ] }
        """).creditNames(now: now)
        XCTAssertEqual(names.map(\.short), ["Two resets", "Two resets"])
    }

    func testAnIneligibleAccountHasNoNames() throws {
        let names = try status("""
        { "eligible": false,
          "grants": [{ "id": "g", "resets_left": 1, "ends_at": "2027-03-01T00:00:00+00:00", "label": "A reset" }] }
        """).creditNames(now: now)
        XCTAssertTrue(names.isEmpty)
    }

    func testTheClaimTargetIsTheGrantAnthropicWillSpend() throws {
        let target = try XCTUnwrap(status(threeGrants).claimTarget)
        XCTAssertEqual(target.full, "New model launch: one Fable reset for Max, Team Premium and Enterprise Premium")
        XCTAssertEqual(target.short, "Fable reset")
    }

    func testNoClaimTargetWithoutALabel() throws {
        let target = try status("""
        { "eligible": true,
          "grants": [{ "id": "g", "resets_left": 1, "ends_at": "2027-03-01T00:00:00+00:00" }],
          "next_grant_id": "g" }
        """).claimTarget
        XCTAssertNil(target)
    }
}
