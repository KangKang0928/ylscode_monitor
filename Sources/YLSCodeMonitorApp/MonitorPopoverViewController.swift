import AppKit
import YLSCodeMonitorCore

@MainActor
final class MonitorPopoverViewController: NSViewController {
    var onAppearanceChanged: ((AppearancePreference) -> Void)?

    private let tokenStore: KeychainTokenStore
    private let settings: SettingsStore
    private let formatter: UsageFormatter
    private let refreshHandler: () -> Void
    private let quitHandler: () -> Void

    private let titleLabel = NSTextField(labelWithString: "伊莉思 Code 用量监控")
    private let syncDot = StatusDotView()
    private let syncLabel = NSTextField(labelWithString: "等待同步")
    private let ringView = UsageRingView()
    private let weeklyTitleLabel = NSTextField(labelWithString: "本周用量")
    private let weeklyLabel = NSTextField(labelWithString: "-- / --")
    private let progressView = ProgressBarView()
    private let dailyValueLabel = NSTextField(labelWithString: "--")
    private let remainingValueLabel = NSTextField(labelWithString: "--")
    private let requestValueLabel = NSTextField(labelWithString: "--")
    private let usageRateValueLabel = NSTextField(labelWithString: "--")
    private let tokenStateLabel = NSTextField(labelWithString: "Token 未配置")
    private let logsStack = NSStackView()
    private let appearanceControl = NSSegmentedControl(labels: AppearancePreference.allCases.map(\.displayName), trackingMode: .selectOne, target: nil, action: nil)

    init(
        tokenStore: KeychainTokenStore,
        settings: SettingsStore,
        formatter: UsageFormatter,
        refreshHandler: @escaping () -> Void,
        quitHandler: @escaping () -> Void
    ) {
        self.tokenStore = tokenStore
        self.settings = settings
        self.formatter = formatter
        self.refreshHandler = refreshHandler
        self.quitHandler = quitHandler
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func loadView() {
        let visualView = NSVisualEffectView()
        visualView.material = .popover
        visualView.blendingMode = .behindWindow
        visualView.state = .active
        visualView.wantsLayer = true
        visualView.layer?.cornerRadius = 18
        view = visualView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildLayout()
        updateAppearanceSelection(settings.appearancePreference)
        updateTokenState()
    }

    func setLoading() {
        syncDot.state = .warning
        syncLabel.stringValue = "正在同步..."
    }

    func showMissingToken() {
        ringView.percentage = 0
        progressView.percentage = 0
        weeklyTitleLabel.stringValue = "本周用量"
        weeklyLabel.stringValue = "等待 Token"
        dailyValueLabel.stringValue = "--"
        remainingValueLabel.stringValue = "--"
        requestValueLabel.stringValue = "--"
        usageRateValueLabel.stringValue = "--"
        syncDot.state = .warning
        syncLabel.stringValue = "未配置"
        renderLogs([UsageLogItem(title: "请先设置 Token", tokens: 0, cost: 0, createdAt: "")])
        updateTokenState()
    }

    func showError(_ message: String) {
        syncDot.state = .error
        syncLabel.stringValue = "同步失败"
        ringView.percentage = 0
        progressView.percentage = 0
        weeklyTitleLabel.stringValue = "本周用量"
        weeklyLabel.stringValue = "同步失败"
        dailyValueLabel.stringValue = "--"
        remainingValueLabel.stringValue = "--"
        requestValueLabel.stringValue = "--"
        usageRateValueLabel.stringValue = "--"
        renderLogs([UsageLogItem(title: friendlyError(message), tokens: 0, cost: 0, createdAt: "")])
    }

    func render(snapshot: UsageSnapshot, logs: [UsageLogItem]) {
        let percentage = percentage(from: snapshot.weekly.usedPercentageText)
        ringView.percentage = percentage
        progressView.percentage = percentage
        weeklyLabel.stringValue = formatter.weeklySubtitle(for: snapshot)
        dailyValueLabel.stringValue = formatter.costText(snapshot.daily.totalCost)
        remainingValueLabel.stringValue = formatter.remainingQuotaText(for: snapshot)
        requestValueLabel.stringValue = formatter.number(snapshot.weekly.requestCount)
        usageRateValueLabel.stringValue = snapshot.weekly.usedPercentageText
        syncDot.state = .ok
        syncLabel.stringValue = "刚刚同步"
        renderLogs(logs)
        updateTokenState()
    }

    func updateAppearanceSelection(_ preference: AppearancePreference) {
        appearanceControl.selectedSegment = AppearancePreference.allCases.firstIndex(of: preference) ?? 0
    }

    private func buildLayout() {
        let root = NSStackView()
        root.orientation = .vertical
        root.spacing = 0
        root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)

        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            root.topAnchor.constraint(equalTo: view.topAnchor),
            root.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        root.addArrangedSubview(headerView())
        root.addArrangedSubview(separator())

        let content = NSStackView()
        content.orientation = .vertical
        content.spacing = 14
        content.edgeInsets = NSEdgeInsets(top: 16, left: 20, bottom: 16, right: 20)
        root.addArrangedSubview(content)

        content.addArrangedSubview(usageHeroView())
        content.addArrangedSubview(metricCardsView())
        content.addArrangedSubview(tokenBannerView())
        content.addArrangedSubview(appearanceView())
        content.addArrangedSubview(logsSectionView())
        content.addArrangedSubview(actionBar())
    }

    private func headerView() -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.heightAnchor.constraint(equalToConstant: 66).isActive = true

        titleLabel.font = .systemFont(ofSize: 18, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail

        syncLabel.font = .systemFont(ofSize: 13, weight: .medium)
        syncLabel.textColor = .secondaryLabelColor

        let status = NSStackView(views: [syncDot, syncLabel])
        status.orientation = .horizontal
        status.alignment = .centerY
        status.spacing = 7

        let refreshButton = pillButton(title: "刷新", symbol: "arrow.clockwise", action: #selector(refreshTapped))

        let row = NSStackView(views: [titleLabel, NSView(), status, refreshButton])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 22),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -22),
            row.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])

        return container
    }

    private func usageHeroView() -> NSView {
        ringView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            ringView.widthAnchor.constraint(equalToConstant: 112),
            ringView.heightAnchor.constraint(equalToConstant: 112)
        ])

        weeklyTitleLabel.font = .systemFont(ofSize: 15, weight: .medium)
        weeklyTitleLabel.textColor = .labelColor
        weeklyLabel.font = .monospacedDigitSystemFont(ofSize: 24, weight: .semibold)
        weeklyLabel.lineBreakMode = .byClipping
        weeklyLabel.maximumNumberOfLines = 1
        weeklyLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        progressView.translatesAutoresizingMaskIntoConstraints = false
        progressView.heightAnchor.constraint(equalToConstant: 11).isActive = true

        let labels = NSStackView(views: [weeklyTitleLabel, weeklyLabel, progressView])
        labels.orientation = .vertical
        labels.spacing = 13
        labels.setCustomSpacing(8, after: weeklyTitleLabel)
        labels.alignment = .leading
        progressView.widthAnchor.constraint(equalTo: labels.widthAnchor).isActive = true

        let hero = NSStackView(views: [ringView, labels])
        hero.orientation = .horizontal
        hero.alignment = .centerY
        hero.spacing = 24
        hero.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.addSubview(hero)
        NSLayoutConstraint.activate([
            hero.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 4),
            hero.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -4),
            hero.topAnchor.constraint(equalTo: container.topAnchor, constant: 2),
            hero.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -4)
        ])
        return container
    }

    private func metricCardsView() -> NSView {
        let cards = [
            metricCard(symbol: "chart.line.uptrend.xyaxis", title: "今日用量", valueLabel: dailyValueLabel, tint: .systemBlue),
            metricCard(symbol: "cylinder.split.1x2", title: "剩余额度", valueLabel: remainingValueLabel, tint: .systemOrange),
            metricCard(symbol: "paperplane", title: "请求次数", valueLabel: requestValueLabel, tint: .systemIndigo),
            metricCard(symbol: "gauge.with.dots.needle.bottom.50percent", title: "使用率", valueLabel: usageRateValueLabel, tint: .systemTeal)
        ]
        let stack = NSStackView(views: cards)
        stack.orientation = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 11
        cards.forEach { $0.heightAnchor.constraint(equalToConstant: 78).isActive = true }
        return stack
    }

    private func metricCard(symbol: String, title: String, valueLabel: NSTextField, tint: NSColor) -> NSView {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 19, weight: .medium)
        icon.contentTintColor = tint
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 22),
            icon.heightAnchor.constraint(equalToConstant: 22)
        ])

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = .secondaryLabelColor
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        valueLabel.lineBreakMode = .byClipping
        valueLabel.maximumNumberOfLines = 1
        valueLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let titleRow = NSStackView(views: [icon, titleLabel])
        titleRow.orientation = .horizontal
        titleRow.alignment = .centerY
        titleRow.spacing = 8

        let stack = NSStackView(views: [titleRow, valueLabel])
        stack.orientation = .vertical
        stack.spacing = 11
        stack.translatesAutoresizingMaskIntoConstraints = false

        let container = CardView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            stack.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])
        return container
    }

    private func tokenBannerView() -> NSView {
        let container = AccentBannerView()
        let icon = RoundedSymbolView(symbol: "lock.fill", tint: .systemTeal)

        tokenStateLabel.font = .systemFont(ofSize: 15, weight: .medium)
        tokenStateLabel.lineBreakMode = .byTruncatingTail

        let button = pillButton(title: "设置 Token", symbol: nil, action: #selector(setTokenTapped))
        let row = NSStackView(views: [icon, tokenStateLabel, NSView(), button])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)

        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(equalToConstant: 54),
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            row.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])
        return container
    }

    private func appearanceView() -> NSView {
        let label = NSTextField(labelWithString: "外观")
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .secondaryLabelColor
        appearanceControl.target = self
        appearanceControl.action = #selector(appearanceChanged)
        appearanceControl.segmentStyle = .rounded
        appearanceControl.widthAnchor.constraint(equalToConstant: 210).isActive = true

        let row = NSStackView(views: [label, NSView(), appearanceControl])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        return row
    }

    private func logsSectionView() -> NSView {
        let title = NSTextField(labelWithString: "最近使用记录")
        title.font = .systemFont(ofSize: 15, weight: .semibold)

        let more = NSButton(title: "查看更多", target: self, action: #selector(openDocs))
        more.bezelStyle = .inline
        more.contentTintColor = .systemBlue

        let header = NSStackView(views: [title, NSView(), more])
        header.orientation = .horizontal
        header.alignment = .centerY

        logsStack.orientation = .vertical
        logsStack.spacing = 0
        renderLogs([])

        let card = CardView()
        let wrappedLogs = NSStackView(views: [logsStack])
        wrappedLogs.orientation = .vertical
        wrappedLogs.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(wrappedLogs)
        NSLayoutConstraint.activate([
            wrappedLogs.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            wrappedLogs.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            wrappedLogs.topAnchor.constraint(equalTo: card.topAnchor),
            wrappedLogs.bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])

        let section = NSStackView(views: [header, card])
        section.orientation = .vertical
        section.spacing = 9
        return section
    }

    private func actionBar() -> NSView {
        let website = footerButton(title: "打开官网", symbol: "arrow.up.right.square", action: #selector(openWebsite))
        let docs = footerButton(title: "API 文档", symbol: "arrow.up.right.square", action: #selector(openDocs))
        let quit = footerButton(title: "退出", symbol: "power", action: #selector(quitTapped))

        let stack = NSStackView(views: [website, docs, quit])
        stack.orientation = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 10
        [website, docs, quit].forEach { $0.heightAnchor.constraint(equalToConstant: 40).isActive = true }
        return stack
    }

    private func renderLogs(_ logs: [UsageLogItem]) {
        logsStack.arrangedSubviews.forEach { view in
            logsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let rows: [NSView]
        if logs.isEmpty {
            rows = [logRow(time: "等待", method: "INFO", path: "暂无记录或等待同步", detail: "")]
        } else {
            rows = logs.prefix(3).map { item in
                logRow(
                    time: displayTime(from: item.createdAt),
                    method: item.tokens > 0 || item.cost > 0 ? "POST" : "INFO",
                    path: item.title,
                    detail: logDetail(for: item)
                )
            }
        }

        for (index, row) in rows.enumerated() {
            logsStack.addArrangedSubview(row)
            if index < rows.count - 1 {
                logsStack.addArrangedSubview(separator(leftInset: 14, rightInset: 14))
            }
        }
    }

    private func logRow(time: String, method: String, path: String, detail: String) -> NSView {
        let timeLabel = logLabel(time, width: 52, color: .secondaryLabelColor)
        let methodLabel = badgeLabel(method)
        let pathLabel = logLabel(path, width: 150, color: .labelColor)
        let detailLabel = logLabel(detail, width: 150, color: .secondaryLabelColor)
        let chevron = NSImageView(image: NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil) ?? NSImage())
        chevron.contentTintColor = .tertiaryLabelColor
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.widthAnchor.constraint(equalToConstant: 12).isActive = true

        let row = NSStackView(views: [statusBullet(), timeLabel, methodLabel, pathLabel, NSView(), detailLabel, chevron])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 10)
        return row
    }

    private func logLabel(_ text: String, width: CGFloat, color: NSColor) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = color
        label.lineBreakMode = .byTruncatingMiddle
        label.maximumNumberOfLines = 1
        label.widthAnchor.constraint(equalToConstant: width).isActive = true
        return label
    }

    private func logDetail(for item: UsageLogItem) -> String {
        guard item.tokens > 0 || item.cost > 0 else { return "" }
        if item.cost > 0, item.tokens > 0 {
            return "\(formatter.costText(item.cost)) · \(formatter.number(item.tokens)) tokens"
        }
        if item.cost > 0 {
            return formatter.costText(item.cost)
        }
        return "\(formatter.number(item.tokens)) tokens"
    }

    private func badgeLabel(_ text: String) -> NSTextField {
        let label = PaddingLabel(text: text)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .systemBlue
        label.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.12)
        label.wantsLayer = true
        label.layer?.cornerRadius = 6
        return label
    }

    private func statusBullet() -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.systemTeal.cgColor
        view.layer?.cornerRadius = 3
        view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: 6),
            view.heightAnchor.constraint(equalToConstant: 6)
        ])
        return view
    }

    private func updateTokenState() {
        let hasToken = ((try? tokenStore.loadToken()) ?? nil)?.isEmpty == false
        tokenStateLabel.stringValue = hasToken ? "Token 已保存到钥匙串" : "Token 未配置"
    }

    private func percentage(from text: String) -> Double {
        let value = text.replacingOccurrences(of: "%", with: "")
        return min(max((Double(value) ?? 0) / 100, 0), 1)
    }

    private func displayTime(from rawValue: String) -> String {
        if rawValue.count >= 19, let timeStart = rawValue.firstIndex(of: "T") {
            let start = rawValue.index(after: timeStart)
            let end = rawValue.index(start, offsetBy: 8, limitedBy: rawValue.endIndex) ?? rawValue.endIndex
            return String(rawValue[start..<end])
        }
        return rawValue.isEmpty ? "--:--:--" : rawValue
    }

    private func friendlyError(_ message: String) -> String {
        if message.contains("Token") || message.contains("401") || message.contains("403") {
            return "Token 无效或已过期"
        }
        if message.contains("钥匙串") {
            return "钥匙串读取失败"
        }
        if message.contains("结构") || message.contains("format") || message.contains("decode") || message.contains("DecodingError") {
            return "接口返回结构异常"
        }
        if message.contains("network") || message.contains("offline") || message.contains("timed") || message.contains("Internet") {
            return "网络请求失败"
        }
        return "同步失败，请稍后重试"
    }

    private func separator(leftInset: CGFloat = 0, rightInset: CGFloat = 0) -> NSView {
        let container = NSView()
        let line = NSBox()
        line.boxType = .separator
        line.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: leftInset),
            line.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -rightInset),
            line.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            container.heightAnchor.constraint(equalToConstant: 1)
        ])
        return container
    }

    private func pillButton(title: String, symbol: String?, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        if let symbol, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: title) {
            image.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
        }
        button.bezelStyle = .rounded
        button.controlSize = .large
        return button
    }

    private func footerButton(title: String, symbol: String, action: Selector) -> NSButton {
        let button = pillButton(title: title, symbol: symbol, action: action)
        button.font = .systemFont(ofSize: 14, weight: .medium)
        return button
    }

    @objc private func refreshTapped() {
        refreshHandler()
    }

    @objc private func setTokenTapped() {
        let alert = NSAlert()
        alert.messageText = "设置伊莉思 Code Token"
        alert.informativeText = "Token 会保存到 macOS 钥匙串。只需填写 Token 本体，不要包含 Bearer 前缀。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")

        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 28))
        field.placeholderString = "yls-..."
        alert.accessoryView = field

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let token = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else {
            tokenStateLabel.stringValue = "请输入 Token"
            return
        }
        do {
            try tokenStore.saveToken(token)
            tokenStateLabel.stringValue = "Token 已保存到钥匙串"
            refreshHandler()
        } catch {
            tokenStateLabel.stringValue = "保存失败"
        }
    }

    @objc private func appearanceChanged() {
        let index = max(0, appearanceControl.selectedSegment)
        let preference = AppearancePreference.allCases[index]
        settings.appearancePreference = preference
        onAppearanceChanged?(preference)
    }

    @objc private func openWebsite() {
        NSWorkspace.shared.open(URL(string: "https://ylscode.com")!)
    }

    @objc private func openDocs() {
        NSWorkspace.shared.open(URL(string: "https://s.apifox.cn/e253e444-15c7-4c0f-8358-51c12ab33a1d")!)
    }

    @objc private func quitTapped() {
        quitHandler()
    }
}

@MainActor
final class UsageRingView: NSView {
    var percentage: Double = 0 {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let drawingBounds = bounds.insetBy(dx: 10, dy: 10)
        let lineWidth: CGFloat = 11
        let center = CGPoint(x: drawingBounds.midX, y: drawingBounds.midY)
        let radius = min(drawingBounds.width, drawingBounds.height) / 2 - lineWidth / 2
        let startAngle: CGFloat = 90
        let endAngle = startAngle - 360 * percentage

        let background = NSBezierPath()
        background.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        background.lineWidth = lineWidth
        background.lineCapStyle = .round
        NSColor.quaternaryLabelColor.withAlphaComponent(0.9).setStroke()
        background.stroke()

        let progress = NSBezierPath()
        progress.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
        progress.lineWidth = lineWidth
        progress.lineCapStyle = .round
        NSColor.systemTeal.setStroke()
        progress.stroke()

        let percentText = "\(Int((percentage * 100).rounded()))%"
        let usedText = "已使用"
        let percentAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 23, weight: .bold),
            .foregroundColor: NSColor.labelColor
        ]
        let usedAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.secondaryLabelColor
        ]
        let percentSize = percentText.size(withAttributes: percentAttributes)
        let usedSize = usedText.size(withAttributes: usedAttributes)
        percentText.draw(at: CGPoint(x: center.x - percentSize.width / 2, y: center.y - 4), withAttributes: percentAttributes)
        usedText.draw(at: CGPoint(x: center.x - usedSize.width / 2, y: center.y - 24), withAttributes: usedAttributes)
    }
}

@MainActor
final class ProgressBarView: NSView {
    var percentage: Double = 0 {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let rect = bounds.insetBy(dx: 0, dy: 2)
        let background = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
        NSColor.quaternaryLabelColor.withAlphaComponent(0.9).setFill()
        background.fill()

        let width = max(rect.height, rect.width * percentage)
        let progressRect = NSRect(x: rect.minX, y: rect.minY, width: width, height: rect.height)
        let progress = NSBezierPath(roundedRect: progressRect, xRadius: rect.height / 2, yRadius: rect.height / 2)
        NSColor.systemTeal.setFill()
        progress.fill()
    }
}

@MainActor
class CardView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyStyle()
    }

    override func layout() {
        super.layout()
        applyStyle()
    }

    func applyStyle() {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let background = isDark ? NSColor.controlBackgroundColor.withAlphaComponent(0.62) : NSColor.white.withAlphaComponent(0.54)
        layer?.backgroundColor = background.cgColor
        layer?.borderColor = NSColor.separatorColor.withAlphaComponent(isDark ? 0.34 : 0.48).cgColor
        layer?.borderWidth = 1
    }
}

@MainActor
final class AccentBannerView: CardView {
    override func applyStyle() {
        super.applyStyle()
        layer?.backgroundColor = NSColor.systemTeal.withAlphaComponent(0.10).cgColor
        layer?.borderColor = NSColor.systemTeal.withAlphaComponent(0.28).cgColor
    }
}

@MainActor
final class RoundedSymbolView: NSView {
    init(symbol: String, tint: NSColor) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.backgroundColor = tint.cgColor
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 32),
            heightAnchor.constraint(equalToConstant: 32)
        ])

        let imageView = NSImageView()
        imageView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        imageView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .bold)
        imageView.contentTintColor = .white
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        nil
    }
}

@MainActor
final class StatusDotView: NSView {
    enum State {
        case ok
        case warning
        case error
    }

    var state: State = .warning {
        didSet { updateColor() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 4
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 8),
            heightAnchor.constraint(equalToConstant: 8)
        ])
        updateColor()
    }

    required init?(coder: NSCoder) {
        nil
    }

    private func updateColor() {
        switch state {
        case .ok:
            layer?.backgroundColor = NSColor.systemTeal.cgColor
        case .warning:
            layer?.backgroundColor = NSColor.systemOrange.cgColor
        case .error:
            layer?.backgroundColor = NSColor.systemRed.cgColor
        }
    }
}

@MainActor
final class PaddingLabel: NSTextField {
    var textInsets = NSEdgeInsets(top: 3, left: 7, bottom: 3, right: 7)

    convenience init(text: String) {
        self.init(labelWithString: text)
        isBezeled = false
        isEditable = false
        drawsBackground = true
        alignment = .center
    }

    override var intrinsicContentSize: NSSize {
        let size = super.intrinsicContentSize
        return NSSize(width: size.width + textInsets.left + textInsets.right, height: size.height + textInsets.top + textInsets.bottom)
    }

    override func draw(_ dirtyRect: NSRect) {
        let insetRect = bounds.insetBy(dx: textInsets.left, dy: textInsets.top)
        super.draw(insetRect)
    }
}
