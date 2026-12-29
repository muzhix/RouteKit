// swift-tools-version: 6.0
import PackageDescription

let strict: [SwiftSetting] = [
    .swiftLanguageMode(.v6)
]

let package = Package(
    name: "RouteKit",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "RouteKit", targets: ["RouteKitApp"]),
        .library(name: "RouteKitDomain", targets: ["RouteKitDomain"]),
        .library(name: "RouteKitCore", targets: ["RouteKitCore"]),
    ],
    targets: [
        .target(
            name: "RouteKitDomain",
            swiftSettings: strict
        ),
        .target(
            name: "RouteKitStorage",
            dependencies: ["RouteKitDomain"],
            swiftSettings: strict
        ),
        .target(
            name: "RouteKitSystem",
            dependencies: ["RouteKitDomain"],
            swiftSettings: strict
        ),
        .target(
            name: "RouteKitCore",
            dependencies: ["RouteKitDomain", "RouteKitStorage", "RouteKitSystem"],
            swiftSettings: strict
        ),
        .executableTarget(
            name: "RouteKitApp",
            dependencies: ["RouteKitCore", "RouteKitDomain"],
            resources: [
                .copy("Brand")
            ],
            swiftSettings: strict
        ),
        .testTarget(
            name: "RouteKitDomainTests",
            dependencies: ["RouteKitDomain"],
            swiftSettings: strict
        ),
        .testTarget(
            name: "RouteKitStorageTests",
            dependencies: ["RouteKitStorage", "RouteKitDomain"],
            swiftSettings: strict
        ),
        .testTarget(
            name: "RouteKitSystemTests",
            dependencies: ["RouteKitSystem", "RouteKitDomain"],
            swiftSettings: strict
        ),
        .testTarget(
            name: "RouteKitCoreTests",
            dependencies: ["RouteKitCore", "RouteKitDomain", "RouteKitStorage", "RouteKitSystem"],
            swiftSettings: strict
        ),
        .testTarget(
            name: "RouteKitAppTests",
            dependencies: ["RouteKitApp", "RouteKitDomain"],
            swiftSettings: strict
        ),
    ]
)
