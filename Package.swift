// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RMG",
    platforms: [.macOS("27.0")],
    targets: [
        .executableTarget(
            name: "RMG",
            path: "Sources/RMG",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        )
    ]
)
