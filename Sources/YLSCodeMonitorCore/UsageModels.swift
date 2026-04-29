import Foundation

public struct UsageSnapshot: Equatable {
    public let email: String
    public let today: String
    public let weekly: UsageMetrics
    public let daily: UsageMetrics
    public let packages: [PackageSummary]
    public let accountBalance: Double

    public var remainingQuota: Double {
        weekly.remainingQuota > 0 ? weekly.remainingQuota : daily.remainingQuota
    }

    public init(
        email: String,
        today: String,
        weekly: UsageMetrics,
        daily: UsageMetrics,
        packages: [PackageSummary],
        accountBalance: Double
    ) {
        self.email = email
        self.today = today
        self.weekly = weekly
        self.daily = daily
        self.packages = packages
        self.accountBalance = accountBalance
    }

    public static func decode(from data: Data) throws -> UsageSnapshot {
        let response: InfoResponse
        do {
            response = try JSONDecoder().decode(InfoResponse.self, from: data)
        } catch {
            throw UsageDecodingError.apiError("接口返回的数据结构无法识别，请检查 Token 或稍后重试。")
        }
        if let code = response.code, ![0, 200].contains(code) {
            throw UsageDecodingError.apiError(response.msg ?? "接口返回非成功状态")
        }

        let state = response.state ?? response.data ?? ResponseState()
        let weekly = state.userPackgeUsageWeek ?? state.userPackageUsageWeek ?? UsageMetricsResponse()
        let daily = state.userPackgeUsage ?? state.userPackageUsage ?? UsageMetricsResponse()
        let package = state.package ?? PackageResponse()

        return UsageSnapshot(
            email: state.user?.email ?? "未返回邮箱",
            today: state.toDay ?? Self.todayString(),
            weekly: UsageMetrics(response: weekly, fallbackTotalQuota: package.weeklyQuota),
            daily: UsageMetrics(response: daily, fallbackTotalQuota: package.totalQuota),
            packages: (package.packages ?? []).map(PackageSummary.init(response:)),
            accountBalance: state.userAccountInfo?.totalBalance ?? 0
        )
    }

    private static func todayString() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}

public struct UsageMetrics: Equatable {
    public let totalTokens: Int
    public let inputTokens: Int
    public let outputTokens: Int
    public let totalCost: Double
    public let requestCount: Int
    public let totalQuota: Double
    public let remainingQuota: Double
    public let usedPercentageText: String

    public init(
        totalTokens: Int,
        inputTokens: Int,
        outputTokens: Int,
        totalCost: Double,
        requestCount: Int,
        totalQuota: Double,
        remainingQuota: Double,
        usedPercentageText: String
    ) {
        self.totalTokens = totalTokens
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.totalCost = totalCost
        self.requestCount = requestCount
        self.totalQuota = totalQuota
        self.remainingQuota = remainingQuota
        self.usedPercentageText = usedPercentageText
    }

    fileprivate init(response: UsageMetricsResponse, fallbackTotalQuota: Double?) {
        let totalQuota = response.totalQuota ?? fallbackTotalQuota ?? 0
        let percentage = response.usedPercentage ?? UsageMetrics.percentText(
            used: response.totalCost ?? 0,
            total: totalQuota
        )
        self.init(
            totalTokens: response.totalTokens ?? 0,
            inputTokens: response.inputTokens ?? 0,
            outputTokens: response.outputTokens ?? 0,
            totalCost: response.totalCost ?? 0,
            requestCount: response.requestCount ?? 0,
            totalQuota: totalQuota,
            remainingQuota: response.remainingQuota ?? 0,
            usedPercentageText: percentage
        )
    }

    private static func percentText(used: Double, total: Double) -> String {
        guard total > 0 else { return "0%" }
        let value = Int((used / total * 100).rounded())
        return "\(value)%"
    }
}

public struct PackageSummary: Equatable {
    public let type: String
    public let status: String
    public let quota: Int
    public let expiresAt: String

    public init(type: String, status: String, quota: Int, expiresAt: String) {
        self.type = type
        self.status = status
        self.quota = quota
        self.expiresAt = expiresAt
    }

    fileprivate init(response: PackageItemResponse) {
        self.init(
            type: response.packageType ?? response.subType ?? "package",
            status: response.packageStatus ?? "unknown",
            quota: response.packageQuota ?? response.amount ?? 0,
            expiresAt: response.expiresAt ?? ""
        )
    }
}

public enum UsageDecodingError: Error, LocalizedError, Equatable {
    case apiError(String)

    public var errorDescription: String? {
        switch self {
        case .apiError(let message):
            return message
        }
    }
}

private struct InfoResponse: Decodable {
    let code: Int?
    let msg: String?
    let state: ResponseState?
    let data: ResponseState?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = container.decodeLossyIntIfPresent(forKey: .code)
        msg = container.decodeLossyStringIfPresent(forKey: .msg)
        state = try container.decodeIfPresent(ResponseState.self, forKey: .state)
        data = try container.decodeIfPresent(ResponseState.self, forKey: .data)
    }

    enum CodingKeys: String, CodingKey {
        case code
        case msg
        case state
        case data
    }
}

private struct ResponseState: Decodable {
    let toDay: String?
    let user: UserResponse?
    let package: PackageResponse?
    let userPackgeUsageWeek: UsageMetricsResponse?
    let userPackageUsageWeek: UsageMetricsResponse?
    let userPackgeUsage: UsageMetricsResponse?
    let userPackageUsage: UsageMetricsResponse?
    let userAccountInfo: AccountResponse?

    init() {
        toDay = nil
        user = nil
        package = nil
        userPackgeUsageWeek = nil
        userPackageUsageWeek = nil
        userPackgeUsage = nil
        userPackageUsage = nil
        userAccountInfo = nil
    }

    enum CodingKeys: String, CodingKey {
        case toDay
        case user
        case package
        case userPackgeUsageWeek = "userPackgeUsage_week"
        case userPackageUsageWeek = "userPackageUsage_week"
        case userPackgeUsage
        case userPackageUsage
        case userAccountInfo
    }
}

private struct UserResponse: Decodable {
    let email: String?
}

private struct PackageResponse: Decodable {
    let totalQuota: Double?
    let weeklyQuota: Double?
    let packages: [PackageItemResponse]?

    init() {
        totalQuota = nil
        weeklyQuota = nil
        packages = nil
    }

    enum CodingKeys: String, CodingKey {
        case totalQuota = "total_quota"
        case weeklyQuota
        case packages
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        totalQuota = container.decodeLossyDoubleIfPresent(forKey: .totalQuota)
        weeklyQuota = container.decodeLossyDoubleIfPresent(forKey: .weeklyQuota)
        packages = try container.decodeIfPresent([PackageItemResponse].self, forKey: .packages)
    }
}

private struct PackageItemResponse: Decodable {
    let subType: String?
    let packageType: String?
    let amount: Int?
    let packageQuota: Int?
    let packageStatus: String?
    let expiresAt: String?

    enum CodingKeys: String, CodingKey {
        case subType = "sub_type"
        case packageType = "package_type"
        case amount
        case packageQuota = "package_quota"
        case packageStatus = "package_status"
        case expiresAt = "expires_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        subType = container.decodeLossyStringIfPresent(forKey: .subType)
        packageType = container.decodeLossyStringIfPresent(forKey: .packageType)
        amount = container.decodeLossyIntIfPresent(forKey: .amount)
        packageQuota = container.decodeLossyIntIfPresent(forKey: .packageQuota)
        packageStatus = container.decodeLossyStringIfPresent(forKey: .packageStatus)
        expiresAt = container.decodeLossyStringIfPresent(forKey: .expiresAt)
    }
}

private struct UsageMetricsResponse: Decodable {
    let inputTokens: Int?
    let outputTokens: Int?
    let totalTokens: Int?
    let totalCost: Double?
    let requestCount: Int?
    let totalQuota: Double?
    let remainingQuota: Double?
    let usedPercentage: String?

    init() {
        inputTokens = nil
        outputTokens = nil
        totalTokens = nil
        totalCost = nil
        requestCount = nil
        totalQuota = nil
        remainingQuota = nil
        usedPercentage = nil
    }

    enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case totalTokens = "total_tokens"
        case totalCost = "total_cost"
        case requestCount = "request_count"
        case totalQuota = "total_quota"
        case remainingQuota = "remaining_quota"
        case usedPercentage = "used_percentage"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        inputTokens = container.decodeLossyIntIfPresent(forKey: .inputTokens)
        outputTokens = container.decodeLossyIntIfPresent(forKey: .outputTokens)
        totalTokens = container.decodeLossyIntIfPresent(forKey: .totalTokens)
        totalCost = container.decodeLossyDoubleIfPresent(forKey: .totalCost)
        requestCount = container.decodeLossyIntIfPresent(forKey: .requestCount)
        totalQuota = container.decodeLossyDoubleIfPresent(forKey: .totalQuota)
        remainingQuota = container.decodeLossyDoubleIfPresent(forKey: .remainingQuota)
        usedPercentage = container.decodePercentageStringIfPresent(forKey: .usedPercentage)
    }
}

private struct AccountResponse: Decodable {
    let totalBalance: Double?

    enum CodingKeys: String, CodingKey {
        case totalBalance = "total_balance"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        totalBalance = container.decodeLossyDoubleIfPresent(forKey: .totalBalance)
    }
}

private extension KeyedDecodingContainer {
    func decodeLossyIntIfPresent(forKey key: Key) -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) {
            return value
        }
        if let value = try? decodeIfPresent(Double.self, forKey: key) {
            return Int(value.rounded())
        }
        if let value = try? decodeIfPresent(String.self, forKey: key) {
            return Int(Double(value.trimmingCharacters(in: .whitespacesAndNewlines)) ?? .nan)
        }
        return nil
    }

    func decodeLossyDoubleIfPresent(forKey key: Key) -> Double? {
        if let value = try? decodeIfPresent(Double.self, forKey: key) {
            return value
        }
        if let value = try? decodeIfPresent(Int.self, forKey: key) {
            return Double(value)
        }
        if let value = try? decodeIfPresent(String.self, forKey: key) {
            return Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    func decodeLossyStringIfPresent(forKey key: Key) -> String? {
        if let value = try? decodeIfPresent(String.self, forKey: key) {
            return value
        }
        if let value = try? decodeIfPresent(Int.self, forKey: key) {
            return "\(value)"
        }
        if let value = try? decodeIfPresent(Double.self, forKey: key) {
            return "\(value)"
        }
        return nil
    }

    func decodePercentageStringIfPresent(forKey key: Key) -> String? {
        guard let raw = decodeLossyStringIfPresent(forKey: key)?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return raw.contains("%") ? raw : "\(raw)%"
    }
}
