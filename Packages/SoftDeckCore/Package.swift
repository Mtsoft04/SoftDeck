// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SoftDeckCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SoftDeckCore", targets: ["SoftDeckCore"])],
    dependencies: [.package(path: "../SoftDeckModels")],
    targets: [
        .target(name: "SoftDeckCore", dependencies: [.product(name: "SoftDeckModels", package: "SoftDeckModels")]),
        .testTarget(name: "SoftDeckCoreTests", dependencies: ["SoftDeckCore"]),
    ]
)
