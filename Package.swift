// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "desk-lilt",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "DeskLiltCore", targets: ["DeskLiltCore"]),
        .executable(name: "DeskLilt", targets: ["DeskLiltApp"]),
    ],
    targets: [
        .target(name: "DeskLiltCore"),
        .target(name: "DeskLiltSystem", dependencies: ["DeskLiltCore"]),
        .target(name: "Scroll", dependencies: ["DeskLiltCore", "DeskLiltSystem"]),
        .target(name: "WindowSwitcher", dependencies: ["DeskLiltCore", "DeskLiltSystem"]),
        .executableTarget(
            name: "DeskLiltApp",
            dependencies: ["DeskLiltCore", "DeskLiltSystem", "Scroll", "WindowSwitcher"]
        ),
        .testTarget(name: "DeskLiltCoreTests", dependencies: ["DeskLiltCore"]),
        .testTarget(name: "DeskLiltSystemTests", dependencies: ["DeskLiltSystem", "DeskLiltCore"]),
        .testTarget(name: "ScrollTests", dependencies: ["Scroll", "DeskLiltCore"]),
        .testTarget(name: "WindowSwitcherTests", dependencies: ["WindowSwitcher", "DeskLiltCore"]),
    ]
)
