// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SoftDeckUtilities",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SoftDeckUtilities", targets: ["SoftDeckUtilities"])],
    targets: [
        .target(name: "SoftDeckUtilities"),
        .testTarget(name: "SoftDeckUtilitiesTests", dependencies: ["SoftDeckUtilities"]),
    ]
)
