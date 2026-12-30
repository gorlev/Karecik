// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Karecik",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: model, rendering, stitching, measuring, formats. No windows, no permissions.
        .target(name: "KarecikKit"),
        .executableTarget(
            name: "Karecik",
            dependencies: ["KarecikKit"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "KarecikKitTests", dependencies: ["KarecikKit"]),
        .testTarget(name: "KarecikTests", dependencies: ["Karecik", "KarecikKit"]),
    ],
    swiftLanguageModes: [.v5]
)
