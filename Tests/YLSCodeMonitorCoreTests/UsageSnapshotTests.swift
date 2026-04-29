import XCTest
@testable import YLSCodeMonitorCore

final class UsageSnapshotTests: XCTestCase {
    func testDecodesPublicInfoResponseWithMisspelledUsageKeys() throws {
        let json = """
        {
          "code": 0,
          "msg": "ok",
          "state": {
            "toDay": "2026-04-29",
            "user": { "uid": "699e", "email": "dev@example.com" },
            "package": {
              "total_quota": 2000000,
              "weeklyQuota": 500000,
              "package_level": 2,
              "packages": [
                {
                  "package_type": "pro",
                  "package_status": "active",
                  "package_quota": 2000000,
                  "expires_at": "2026-05-31T00:00:00.000Z"
                }
              ]
            },
            "userPackgeUsage_week": {
              "input_tokens": 1000,
              "output_tokens": 2000,
              "total_tokens": 125000,
              "total_cost": 125.5,
              "request_count": 42,
              "total_quota": 500000,
              "remaining_quota": 375000,
              "used_percentage": "25%"
            },
            "userPackgeUsage": {
              "total_tokens": 8200,
              "total_cost": 8.2,
              "request_count": 6,
              "total_quota": 2000000,
              "remaining_quota": 1875000,
              "used_percentage": "6.25%"
            },
            "userAccountInfo": { "total_balance": 18.5, "accountId": null }
          }
        }
        """.data(using: .utf8)!

        let snapshot = try UsageSnapshot.decode(from: json)

        XCTAssertEqual(snapshot.email, "dev@example.com")
        XCTAssertEqual(snapshot.today, "2026-04-29")
        XCTAssertEqual(snapshot.weekly.totalTokens, 125_000)
        XCTAssertEqual(snapshot.weekly.totalCost, 125.5)
        XCTAssertEqual(snapshot.weekly.requestCount, 42)
        XCTAssertEqual(snapshot.weekly.usedPercentageText, "25%")
        XCTAssertEqual(snapshot.daily.totalTokens, 8_200)
        XCTAssertEqual(snapshot.remainingQuota, 375_000)
        XCTAssertEqual(snapshot.accountBalance, 18.5)
        XCTAssertEqual(snapshot.packages.first?.type, "pro")
    }

    func testFormatterProducesCompactStatusBarTitleAndPopoverRows() {
        let snapshot = UsageSnapshot(
            email: "dev@example.com",
            today: "2026-04-29",
            weekly: UsageMetrics(totalTokens: 125_000, inputTokens: 1_000, outputTokens: 2_000, totalCost: 108.86, requestCount: 42, totalQuota: 600, remainingQuota: 491, usedPercentageText: "18.21%"),
            daily: UsageMetrics(totalTokens: 8_200, inputTokens: 100, outputTokens: 200, totalCost: 31.33, requestCount: 6, totalQuota: 120, remainingQuota: 88.67, usedPercentageText: "26.11%"),
            packages: [PackageSummary(type: "pro", status: "active", quota: 2_000_000, expiresAt: "2026-05-31T00:00:00.000Z")],
            accountBalance: 18.5
        )

        let formatter = UsageFormatter(locale: Locale(identifier: "en_US_POSIX"))

        XCTAssertEqual(formatter.statusTitle(for: snapshot), "伊莉思 $108.86")
        XCTAssertEqual(formatter.weeklySubtitle(for: snapshot), "$108.86 / $600.00")
        XCTAssertEqual(formatter.remainingQuotaText(for: snapshot), "$491.00")
        XCTAssertEqual(formatter.costText(snapshot.daily.totalCost), "$31.33")
        XCTAssertEqual(formatter.balanceText(for: snapshot), "18.50")
    }

    func testDecodesLossyApiResponseWithStringAndDoubleNumbers() throws {
        let json = """
        {
          "code": "0",
          "msg": "ok",
          "data": {
            "toDay": "2026-04-29",
            "user": { "email": "real@example.com" },
            "package": {
              "total_quota": "2000000",
              "weeklyQuota": 500000.0,
              "packages": [
                {
                  "package_type": "team",
                  "package_status": "active",
                  "package_quota": "2000000.0",
                  "expires_at": "2026-05-31T00:00:00.000Z"
                }
              ]
            },
            "userPackgeUsage_week": {
              "input_tokens": "1000",
              "output_tokens": 2000.0,
              "total_tokens": "125000.0",
              "total_cost": "108.86",
              "request_count": "42",
              "total_quota": "500000",
              "remaining_quota": 375000.0,
              "used_percentage": 25
            },
            "userPackgeUsage": {
              "total_tokens": "8200",
              "total_cost": 31.33,
              "request_count": "6",
              "remaining_quota": "1875000",
              "used_percentage": 6.25
            },
            "userAccountInfo": { "total_balance": "18.5", "accountId": null }
          }
        }
        """.data(using: .utf8)!

        let snapshot = try UsageSnapshot.decode(from: json)

        XCTAssertEqual(snapshot.email, "real@example.com")
        XCTAssertEqual(snapshot.weekly.totalTokens, 125_000)
        XCTAssertEqual(snapshot.weekly.totalCost, 108.86)
        XCTAssertEqual(snapshot.weekly.outputTokens, 2_000)
        XCTAssertEqual(snapshot.weekly.requestCount, 42)
        XCTAssertEqual(snapshot.weekly.usedPercentageText, "25%")
        XCTAssertEqual(snapshot.packages.first?.quota, 2_000_000)
        XCTAssertEqual(snapshot.accountBalance, 18.5)
    }

    func testTreatsBusinessCode200AsSuccessfulResponse() throws {
        let json = """
        {
          "code": 200,
          "msg": "用户信息",
          "state": {
            "toDay": "2026-04-29",
            "user": { "email": "ok@example.com" },
            "package": { "total_quota": 120, "weeklyQuota": 600, "packages": [] },
            "userPackgeUsage_week": {
              "total_tokens": 12,
              "total_cost": 12.34,
              "request_count": 3,
              "total_quota": 600,
              "remaining_quota": 588,
              "used_percentage": "2%"
            },
            "userPackgeUsage": {
              "total_tokens": 4,
              "total_cost": 1.23,
              "request_count": 1,
              "remaining_quota": 116
            },
            "userAccountInfo": { "total_balance": 0 }
          }
        }
        """.data(using: .utf8)!

        let snapshot = try UsageSnapshot.decode(from: json)

        XCTAssertEqual(snapshot.email, "ok@example.com")
        XCTAssertEqual(snapshot.weekly.totalTokens, 12)
        XCTAssertEqual(snapshot.weekly.totalCost, 12.34)
        XCTAssertEqual(snapshot.weekly.usedPercentageText, "2%")
    }
}
