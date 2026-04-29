// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "YLSCodeMonitor",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "YLSCodeMonitorCore", targets: ["YLSCodeMonitorCore"]),
        .executable(name: "YLSCodeMonitor", targets: ["YLSCodeMonitorApp"])
    ],
    targets: [
        .target(name: "YLSCodeMonitorCore"),
        .executableTarget(
            name: "YLSCodeMonitorApp",
            dependencies: ["YLSCodeMonitorCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Security")
            ]
        ),
        .testTarget(
            name: "YLSCodeMonitorCoreTests",
            dependencies: ["YLSCodeMonitorCore"]
        )
    ]
)
