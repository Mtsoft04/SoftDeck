// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SoftDeckDesignSystem",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SoftDeckDesignSystem", targets: ["SoftDeckDesignSystem"])],
    dependencies: [.package(path: "../SoftDeckModels")],
    targets: [
        .target(
            name: "SoftDeckDesignSystem",
            dependencies: [.product(name: "SoftDeckModels", package: "SoftDeckModels")],
            resources: [.process("Resources")]
        ),
        .testTarget(name: "SoftDeckDesignSystemTests", dependencies: ["SoftDeckDesignSystem"]),
    ]
)
