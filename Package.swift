// swift-tools-version: 6.0
import PackageDescription

// Clean Architecture module graph (dependencies point inward):
//
//   DynamicIslandApp (composition root)
//        │
//        ├── UI ─────────────┐
//        ├── Infrastructure ─┤
//        │                   ▼
//        └──────────► Application ──► Domain
//
// Domain has no dependencies. Application depends only on Domain.
// UI and Infrastructure depend on Application/Domain, never on each other.
let package = Package(
    name: "DynamicIsland",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "DynamicIsland", targets: ["DynamicIslandApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0")
    ],
    targets: [
        .target(name: "Domain"),
        .target(name: "Application", dependencies: ["Domain"]),
        .target(name: "Infrastructure", dependencies: ["Application", "Domain"]),
        .target(name: "UI", dependencies: ["Application", "Domain"]),
        .executableTarget(
            name: "DynamicIslandApp",
            dependencies: [
                "Domain",
                "Application",
                "Infrastructure",
                "UI",
                .product(name: "Sparkle", package: "Sparkle"),
            ]
        ),
        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
        .testTarget(name: "ApplicationTests", dependencies: ["Application", "Domain"]),
        .testTarget(name: "InfrastructureTests", dependencies: ["Infrastructure", "Application", "Domain"]),
        .testTarget(name: "UITests", dependencies: ["UI", "Application", "Domain"]),
    ]
)
