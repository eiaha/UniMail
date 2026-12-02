// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UniMail",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "UniMailCore",
            targets: ["UniMailCore"]
        ),
        .executable(
            name: "UniMail",
            targets: ["UniMail"]
        ),
        .executable(
            name: "unimail-mcp",
            targets: ["UniMailMCP"]
        )
    ],
    targets: [
        .target(
            name: "UniMailCore",
            path: "Sources/UniMailCore",
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("Network"),
                .linkedFramework("Security"),
                .linkedFramework("CryptoKit")
            ]
        ),
        .executableTarget(
            name: "UniMail",
            dependencies: ["UniMailCore"],
            path: "Sources/UniMailApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("WebKit"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "UniMailMCP",
            dependencies: ["UniMailCore"],
            path: "Sources/UniMailMCP"
        ),
        .testTarget(
            name: "UniMailCoreTests",
            dependencies: ["UniMailCore"],
            path: "Tests/UniMailCoreTests"
        )
    ]
)
