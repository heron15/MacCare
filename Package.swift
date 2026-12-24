// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacCare",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "MacCare", targets: ["MacCare"]),
        .library(name: "MacCareCore", targets: ["MacCareCore"]),
    ],
    targets: [
        // Monitoring, process control and cleanup. Contains no UI.
        .target(name: "MacCareCore"),
        // SwiftUI app: stores, screens and design system.
        .executableTarget(name: "MacCare", dependencies: ["MacCareCore"]),
        .testTarget(name: "MacCareCoreTests", dependencies: ["MacCareCore"]),
    ],
    swiftLanguageModes: [.v6]
)
