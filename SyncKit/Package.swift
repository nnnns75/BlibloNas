// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SyncKit",
    platforms: [.iOS(.v16), .tvOS(.v16), .macOS(.v13)],
    products: [.library(name: "SyncKit", targets: ["SyncKit"])],
    dependencies: [
        .package(path: "../Core"),
        .package(url: "https://github.com/amosavian/AMSMB2", exact: "4.0.3"),
    ],
    targets: [
        .target(name: "SyncKit", dependencies: ["Core", "AMSMB2"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "SyncKitTests", dependencies: ["SyncKit"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
