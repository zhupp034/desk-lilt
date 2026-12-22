// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "mac-scroll-helper",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "MacScrollHelperCore",
            targets: ["MacScrollHelperCore"]
        ),
        .executable(
            name: "MacScrollHelper",
            targets: ["MacScrollHelperApp"]
        ),
    ],
    targets: [
        .target(
            name: "MacScrollHelperCore"
        ),
        .executableTarget(
            name: "MacScrollHelperApp",
            dependencies: ["MacScrollHelperCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(
            name: "MacScrollHelperCoreTests",
            dependencies: ["MacScrollHelperCore"]
        ),
    ]
)
