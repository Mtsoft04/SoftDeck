// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SoftDeckCloud",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SoftDeckCloud", targets: ["SoftDeckCloud"])],
    dependencies: [
        .package(path: "../SoftDeckModels"),
        .package(path: "../SoftDeckSecurity"),
        .package(path: "../SoftDeckStorage"),
    ],
    targets: [
        .target(name: "SoftDeckCloud", dependencies: ["SoftDeckModels", "SoftDeckSecurity", "SoftDeckStorage"]),
        .testTarget(
            name: "SoftDeckCloudTests",
            dependencies: ["SoftDeckCloud", "SoftDeckSecurity", "SoftDeckStorage"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
