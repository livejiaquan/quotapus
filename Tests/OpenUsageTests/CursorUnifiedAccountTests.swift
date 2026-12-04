import XCTest
@testable import OpenUsage

/// An account merged into the X Subscription (Cursor, X and Grok) has one weekly included pool, keeps its
/// prepaid credits in `GetComplatCreditBalance`, and pays additional usage from those credits.
final class CursorUnifiedAccountTests: XCTestCase {
    private let weeklyUsage: [String: Any] = [
        "enabled": true,
        "billingCycleStart": "1794728276119",
        "billingCycleEnd": "1795333076119",
        "planUsage": ["autoPercentUsed": 0.108, "totalPercentUsed": 0.108],
        "spendLimitUsage": ["limitType": "user"]
    ]
    private let balance: [String: Any] = ["usdRemainingCents": "581149", "cursorCreditPendingCents": "0"]

    private func status(limitCents: Any?, usedCents: Int, off: Bool = false, availability: String = "available") -> [String: Any] {
        var monthly: [String: Any] = [
            "additionalUsageOff": off, "usedCents": usedCents,
            "periodStart": "2026-11-01T00:00:00.000Z", "resetsAt": "2026-12-01T00:00:00.000Z"
        ]
        monthly["limitCents"] = limitCents ?? NSNull()
        return ["availability": availability, "monthlyUsage": monthly]
    }

    private func map(_ status: [String: Any]?, balance: [String: Any]? = nil) throws -> CursorMappedUsage {
        try CursorUsageMapper.mapUsage(
            usage: weeklyUsage, planName: "Ultra", creditGrants: nil, stripeBalanceCents: 0,
            unified: CursorUnifiedBilling(creditBalance: balance ?? self.balance, usageStatus: status)
        )
    }

    func testCreditsReadTheComplatBalanceAndThePoolIsOneRow() throws {
        let mapped = try map(status(limitCents: nil, usedCents: 0))
        XCTAssertEqual(mapped.lines.map(\.label), ["Credits", "Total usage", "On-demand"])
        guard case .values(_, let values, _, _, _, _) = mapped.lines[0] else { return XCTFail("Credits is not a value row") }
        XCTAssertEqual(values.first?.number ?? 0, 5811.49, accuracy: 0.001)
        XCTAssertNil(mapped.lines.first { $0.label == "Cursor Models" || $0.label == "Other Models" })
    }

    func testAdditionalUsageWithALimitIsAMonthlyBar() throws {
        let mapped = try map(status(limitCents: 10000, usedCents: 2550))
        guard case .progress(_, let used, let limit, _, let resetsAt, _, _) = try XCTUnwrap(mapped.lines.first { $0.label == "On-demand" })
        else { return XCTFail("On-demand is not a bar") }
        XCTAssertEqual(used, 25.5, accuracy: 0.001)
        XCTAssertEqual(limit, 100)
        XCTAssertEqual(resetsAt, OpenUsageISO8601.date(from: "2026-12-01T00:00:00.000Z"))
    }

    func testAdditionalUsageHidesWhenOffOrCappedAtZero() throws {
        XCTAssertNil(try map(status(limitCents: 5000, usedCents: 10, off: true)).lines.first { $0.label == "On-demand" })
        XCTAssertNil(try map(status(limitCents: 0, usedCents: 0)).lines.first { $0.label == "On-demand" })
        XCTAssertNil(try map(status(limitCents: nil, usedCents: 0, availability: "unavailable")).lines.first { $0.label == "On-demand" })
    }

    func testAZeroBalanceStillShowsCredits() throws {
        let mapped = try map(nil, balance: [:])
        guard case .values(_, let values, _, _, _, _) = try XCTUnwrap(mapped.lines.first { $0.label == "Credits" })
        else { return XCTFail("Credits is not a value row") }
        XCTAssertEqual(values.first?.number, 0)
    }

    func testExtraUsageReadsItsSpendFromTheSameBudgetAsItsLimit() throws {
        func onDemand(_ spend: [String: Any]) throws -> (used: Double, limit: Double) {
            let mapped = try CursorUsageMapper.mapUsage(
                usage: ["enabled": true, "planUsage": ["totalPercentUsed": 10], "spendLimitUsage": spend],
                planName: "Team", creditGrants: nil, stripeBalanceCents: 0
            )
            guard case .progress(_, let used, let limit, _, _, _, _) = try XCTUnwrap(mapped.lines.first { $0.label == "On-demand" })
            else { throw NSError(domain: "On-demand is not a bar", code: 0) }
            return (used, limit)
        }

        let personal = try onDemand([
            "individualLimit": 10000, "individualUsed": 0, "individualRemaining": 10000,
            "pooledLimit": 50000, "pooledUsed": 12000, "pooledRemaining": 38000, "totalSpend": 12000, "limitType": "user"
        ])
        XCTAssertEqual(personal.used, 0, "the member spent nothing of their own cap, whatever the team pool spent")
        XCTAssertEqual(personal.limit, 100)

        let pool = try onDemand([
            "pooledLimit": 50000, "pooledUsed": 12000, "pooledRemaining": 38000, "individualUsed": 3400, "limitType": "team"
        ])
        XCTAssertEqual(pool.used, 120, "the pool's spend, not one member's")
        XCTAssertEqual(pool.limit, 500)

        let inferred = try onDemand(["individualLimit": 10000, "individualRemaining": 7500, "pooledUsed": 12000, "totalSpend": 12000])
        XCTAssertEqual(inferred.used, 25, "spend falls back to the same budget's limit minus what's left")

        let ownTotal = try onDemand(["individualLimit": 5000, "individualUsed": 0, "individualRemaining": 4500, "totalSpend": 1200])
        XCTAssertEqual(ownTotal.used, 12, "a personal cap with no team pool still takes totalSpend when individualUsed reads 0")
    }
}
