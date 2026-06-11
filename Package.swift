// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClaudeTokenCounter",
    platforms: [.macOS("26.0")],
    targets: [
        .executableTarget(
            name: "ClaudeTokenCounter",
            path: "Sources/ClaudeTokenCounter",
            swiftSettings: [
                .unsafeFlags(["-parse-as-library"])
            ]
        )
    ]
)
