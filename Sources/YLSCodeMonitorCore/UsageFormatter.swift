import Foundation

public struct UsageFormatter {
    private let numberFormatter: NumberFormatter
    private let balanceFormatter: NumberFormatter

    public init(locale: Locale = .current) {
        let numberFormatter = NumberFormatter()
        numberFormatter.locale = locale
        numberFormatter.numberStyle = .decimal
        numberFormatter.usesGroupingSeparator = true
        numberFormatter.groupingSize = 3
        numberFormatter.maximumFractionDigits = 0
        self.numberFormatter = numberFormatter

        let balanceFormatter = NumberFormatter()
        balanceFormatter.locale = locale
        balanceFormatter.numberStyle = .decimal
        balanceFormatter.usesGroupingSeparator = true
        balanceFormatter.groupingSize = 3
        balanceFormatter.minimumFractionDigits = 2
        balanceFormatter.maximumFractionDigits = 2
        self.balanceFormatter = balanceFormatter

    }

    public func statusTitle(for snapshot: UsageSnapshot) -> String {
        "伊莉思 \(costText(snapshot.weekly.totalCost))"
    }

    public func weeklySubtitle(for snapshot: UsageSnapshot) -> String {
        "\(costText(snapshot.weekly.totalCost)) / \(costText(snapshot.weekly.totalQuota))"
    }

    public func remainingQuotaText(for snapshot: UsageSnapshot) -> String {
        costText(snapshot.remainingQuota)
    }

    public func balanceText(for snapshot: UsageSnapshot) -> String {
        balanceFormatter.string(from: NSNumber(value: snapshot.accountBalance)) ?? String(format: "%.2f", snapshot.accountBalance)
    }

    public func number(_ value: Int) -> String {
        numberFormatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    public func costText(_ value: Double) -> String {
        "$\(balanceFormatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value))"
    }
}
