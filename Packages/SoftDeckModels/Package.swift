// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SoftDeckModels",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SoftDeckModels", targets: ["SoftDeckModels"])],
    targets: [
        .target(name: "SoftDeckModels"),
        .testTarget(name: "SoftDeckModelsTests", dependencies: ["SoftDeckModels"]),
    ]
)
