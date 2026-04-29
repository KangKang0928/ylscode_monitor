import AppKit
import Foundation
import Security
import YLSCodeMonitorCore

@main
struct YLSCodeMonitorMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller = StatusBarController()
    }
}

@MainActor
final class StatusBarController {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let tokenStore = KeychainTokenStore(service: "com.ylscode.monitor", account: "api-token")
    private let settings = SettingsStore()
    private let client = YLSCodeAPIClient()
    private let formatter = UsageFormatter(locale: Locale(identifier: "en_US_POSIX"))
    private lazy var contentController = MonitorPopoverViewController(
        tokenStore: tokenStore,
        settings: settings,
        formatter: formatter,
        refreshHandler: { [weak self] in self?.refresh() },
        quitHandler: { NSApp.terminate(nil) }
    )
    private var refreshTask: Task<Void, Never>?
    private var timer: Timer?

    init() {
        configureStatusItem()
        configurePopover()
        applyAppearance(settings.appearancePreference)
        contentController.onAppearanceChanged = { [weak self] preference in
            self?.applyAppearance(preference)
        }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        button.title = "伊莉思 --"
        if let image = NSImage(systemSymbolName: "gauge.with.dots.needle.bottom.50percent", accessibilityDescription: "伊莉思 Code 用量") {
            image.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
        }
        button.action = #selector(togglePopover(_:))
        button.target = self
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 540, height: 560)
        popover.contentViewController = contentController
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func refresh() {
        refreshTask?.cancel()
        let token: String?
        do {
            token = try tokenStore.loadToken()
        } catch {
            DiagnosticsLogger.shared.log("keychain load failed: \(error.localizedDescription)")
            statusItem.button?.title = "伊莉思 失败"
            contentController.showError("钥匙串读取失败：\(error.localizedDescription)")
            return
        }
        guard let token, !token.isEmpty else {
            DiagnosticsLogger.shared.log("refresh skipped: missing token")
            statusItem.button?.title = "伊莉思 未配置"
            contentController.showMissingToken()
            return
        }

        statusItem.button?.title = "伊莉思 ..."
        contentController.setLoading()
        refreshTask = Task { [client, formatter, token, weak self] in
            do {
                let snapshot = try await client.fetchSnapshot(token: token)
                let logs = await client.fetchLogsNonFatal(token: token)
                await MainActor.run {
                    self?.statusItem.button?.title = formatter.statusTitle(for: snapshot)
                    self?.contentController.render(snapshot: snapshot, logs: logs)
                }
            } catch {
                await MainActor.run {
                    self?.statusItem.button?.title = "伊莉思 失败"
                    self?.contentController.showError(error.localizedDescription)
                }
            }
        }
    }

    private func applyAppearance(_ preference: AppearancePreference) {
        switch preference {
        case .system:
            NSApp.appearance = nil
            popover.appearance = nil
        case .light:
            let appearance = NSAppearance(named: .aqua)
            NSApp.appearance = appearance
            popover.appearance = appearance
        case .dark:
            let appearance = NSAppearance(named: .darkAqua)
            NSApp.appearance = appearance
            popover.appearance = appearance
        }
        contentController.updateAppearanceSelection(preference)
    }
}

final class YLSCodeAPIClient {
    private let baseURL = URL(string: "https://code.ylsagi.com")!
    private let logger = DiagnosticsLogger.shared

    func fetchSnapshot(token: String) async throws -> UsageSnapshot {
        let data = try await get(path: "/codex/info", token: token)
        do {
            return try UsageSnapshot.decode(from: data)
        } catch {
            logger.log("decode /codex/info failed: \(error.localizedDescription); preview=\(logger.responsePreview(data))")
            throw APIError.decoding("用量接口结构无法识别")
        }
    }

    func fetchLogs(token: String) async throws -> [UsageLogItem] {
        let data = try await get(path: "/codex/logs?page=1&page_size=10", token: token)
        return UsageLogItem.decodeList(from: data)
    }

    func fetchLogsNonFatal(token: String) async -> [UsageLogItem] {
        do {
            return try await fetchLogs(token: token)
        } catch {
            logger.log("logs request ignored: \(error.localizedDescription)")
            return []
        }
    }

    private func get(path: String, token: String) async throws -> Data {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        if path.contains("?"), let url = URL(string: baseURL.absoluteString + path) {
            request = URLRequest(url: url)
        }
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 20
        logger.log("request GET \(request.url?.absoluteString ?? path) tokenLength=\(token.count)")
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            logger.log("network \(path) failed: \(error.localizedDescription)")
            throw APIError.network(error.localizedDescription)
        }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            logger.log("response \(path) HTTP \(http.statusCode); preview=\(logger.responsePreview(data))")
            throw APIError.httpStatus(http.statusCode)
        }
        if let http = response as? HTTPURLResponse {
            logger.log("response \(path) HTTP \(http.statusCode) bytes=\(data.count); preview=\(logger.responsePreview(data))")
        }
        return data
    }
}

enum APIError: LocalizedError {
    case httpStatus(Int)
    case network(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .httpStatus(let code):
            if code == 401 || code == 403 {
                return "Token 无效或没有权限（HTTP \(code)）"
            }
            return "接口返回 HTTP \(code)"
        case .network(let message):
            return "网络请求失败：\(message)"
        case .decoding(let message):
            return "\(message)。日志：\(DiagnosticsLogger.shared.path)"
        }
    }
}

struct UsageLogItem: Equatable {
    let title: String
    let tokens: Int
    let cost: Double
    let createdAt: String

    static func decodeList(from data: Data) -> [UsageLogItem] {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let array = firstArray(in: object)
        else {
            return []
        }
        return array.prefix(10).compactMap { item in
            guard let dict = item as? [String: Any] else { return nil }
            let title = (dict["model"] ?? dict["model_name"] ?? dict["api_model"] ?? dict["type"] ?? "调用记录") as? String ?? "调用记录"
            let tokens = intValue(dict["total_tokens"] ?? dict["tokens"]) ?? 0
            let cost = doubleValue(dict["total_cost"] ?? dict["cost"]) ?? 0
            let createdAt = (dict["createdAt"] ?? dict["created_at"] ?? dict["time"] ?? "") as? String ?? ""
            return UsageLogItem(title: title, tokens: tokens, cost: cost, createdAt: createdAt)
        }
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let int = value as? Int {
            return int
        }
        if let double = value as? Double {
            return Int(double.rounded())
        }
        if let number = value as? NSNumber {
            return number.intValue
        }
        if let string = value as? String {
            return Int(Double(string.trimmingCharacters(in: .whitespacesAndNewlines)) ?? .nan)
        }
        return nil
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let double = value as? Double {
            return double
        }
        if let int = value as? Int {
            return Double(int)
        }
        if let number = value as? NSNumber {
            return number.doubleValue
        }
        if let string = value as? String {
            return Double(string.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private static func firstArray(in object: [String: Any]) -> [Any]? {
        for key in ["data", "state", "rows", "list", "records"] {
            if let array = object[key] as? [Any] {
                return array
            }
            if let nested = object[key] as? [String: Any] {
                for nestedKey in ["items", "list", "records", "rows", "data"] {
                    if let array = nested[nestedKey] as? [Any] {
                        return array
                    }
                }
            }
        }
        return nil
    }
}

final class KeychainTokenStore {
    private let service: String
    private let account: String

    init(service: String, account: String) {
        self.service = service
        self.account = account
    }

    func saveToken(_ token: String) throws {
        let data = Data(token.utf8)
        let query = baseQuery()
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.status(status) }
    }

    func loadToken() throws -> String? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw KeychainError.status(status)
        }
        return String(data: data, encoding: .utf8)
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

enum KeychainError: LocalizedError {
    case status(OSStatus)

    var errorDescription: String? {
        switch self {
        case .status(let status):
            return "钥匙串操作失败：\(status)"
        }
    }
}

final class SettingsStore {
    private let defaults = UserDefaults.standard
    private let appearanceKey = "appearancePreference"

    var appearancePreference: AppearancePreference {
        get { AppearancePreference(storedValue: defaults.string(forKey: appearanceKey)) }
        set { defaults.set(newValue.storedValue, forKey: appearanceKey) }
    }
}
