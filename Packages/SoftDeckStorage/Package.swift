// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SoftDeckStorage",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SoftDeckStorage", targets: ["SoftDeckStorage"])],
    dependencies: [.package(path: "../SoftDeckModels")],
    targets: [
        .target(name: "SoftDeckStorage", dependencies: [.product(name: "SoftDeckModels", package: "SoftDeckModels")]),
        .testTarget(name: "SoftDeckStorageTests", dependencies: ["SoftDeckStorage"]),
    ]
)
