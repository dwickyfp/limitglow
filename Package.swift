// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "LimitGlow",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .executable(name: "LimitGlowApp", targets: ["LimitGlowApp"]),
        .library(name: "LimitGlowCore", targets: ["LimitGlowCore"])
    ],
    targets: [
        .executableTarget(name: "LimitGlowApp", dependencies: ["LimitGlowCore"]),
        .target(name: "LimitGlowCore"),
        .testTarget(name: "LimitGlowCoreTests", dependencies: ["LimitGlowCore"], exclude: ["Fixtures"]),
        .testTarget(name: "LimitGlowAppTests", dependencies: ["LimitGlowApp", "LimitGlowCore"])
    ]
)
