// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UsageHUD",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "UsageCore"),
        .target(name: "UsageUI", dependencies: ["UsageCore"]),
        .executableTarget(name: "UsageHUD", dependencies: ["UsageCore", "UsageUI"]),
        .executableTarget(name: "usagectl", dependencies: ["UsageCore"]),
        .testTarget(name: "UsageCoreTests", dependencies: ["UsageCore"]),
        .testTarget(name: "UsageUITests", dependencies: ["UsageUI"]),
    ]
)
