# 伊莉思 Code macOS 用量监控

这是一个原生 macOS 状态栏应用，用公开的伊莉思 Code API 查询用量、套餐额度和最近调用记录。应用常驻菜单栏，不显示 Dock 图标，Token 保存到 macOS 钥匙串。

官网：[https://ylscode.com](https://ylscode.com)

![macOS 状态栏设计图](screenshots/macos-statusbar-design.png)

## 功能

- 常驻菜单栏，显示本周用量百分比。
- 点击展开原生 AppKit popover，查看本周用量、今日用量、剩余额度、请求次数和最近记录。
- Token 在应用内输入，保存到 macOS Keychain。
- 支持外观切换：跟随系统、浅色、深色。
- 支持手动刷新，并每 5 分钟自动刷新一次。
- 内置官网和公开 API 文档入口。

## 构建

需要 macOS 13+ 和 Xcode/Swift 工具链。

```bash
swift test
scripts/build-app.sh
```

构建完成后会生成：

```text
dist/伊莉思 Code 用量监控.app
```

首次运行可以双击这个 `.app`，也可以执行：

```bash
open "dist/伊莉思 Code 用量监控.app"
```

## 使用

1. 打开应用后，菜单栏会出现“伊莉思”状态项。
2. 点击状态项，展开用量监控面板。
3. 在“Token 设置”里粘贴伊莉思 Code API Token，点击“保存 Token”。
4. 应用会把 Token 保存到钥匙串，并立即刷新用量。
5. 在“外观”里选择“跟随系统 / 浅色 / 深色”。

## API

应用基于公开 API：

- 用量概览：`GET https://code.ylsagi.com/codex/info`
- 使用记录：`GET https://code.ylsagi.com/codex/logs?page=1&page_size=10`
- 鉴权：`Authorization: Bearer <token>`
- 文档：[https://s.apifox.cn/e253e444-15c7-4c0f-8358-51c12ab33a1d](https://s.apifox.cn/e253e444-15c7-4c0f-8358-51c12ab33a1d)

## 验证

Swift 核心逻辑测试：

```bash
swift test
```

## 文件

- `Sources/YLSCodeMonitorApp/`：原生 macOS 状态栏应用。
- `Sources/YLSCodeMonitorCore/`：API 响应解析、格式化和外观偏好逻辑。
- `Tests/YLSCodeMonitorCoreTests/`：Swift 单元测试。
- `scripts/build-app.sh`：生成 `.app` 的打包脚本。
- `screenshots/macos-statusbar-design.png`：原生状态栏设计图。
