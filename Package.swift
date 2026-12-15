// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ProView",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ProView", targets: ["ProView"])
    ],
    targets: [
        // Platform-independent logic: parsing, validation, policies, persistence.
        .target(
            name: "ReaderCore",
            path: "Sources/ReaderCore"
        ),
        // AppKit / PDFKit application. UI code is main-actor isolated by default.
        .executableTarget(
            name: "ProView",
            dependencies: ["ReaderCore"],
            path: "Sources/ProView",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        // Self-contained check runner (works with Command Line Tools only).
        .executableTarget(
            name: "ReaderChecks",
            dependencies: ["ReaderCore"],
            path: "Checks/ReaderChecks"
        )
    ]
)
