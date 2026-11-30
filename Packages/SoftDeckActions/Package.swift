// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SoftDeckActions",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SoftDeckActions", targets: ["SoftDeckActions"])],
    dependencies: [
        .package(path: "../SoftDeckModels"),
        .package(path: "../SoftDeckCore"),
        .package(path: "../SoftDeckSecurity"),
    ],
    targets: [
        .target(name: "SoftDeckActions", dependencies: [
            .product(name: "SoftDeckModels", package: "SoftDeckModels"),
            .product(name: "SoftDeckCore", package: "SoftDeckCore"),
            .product(name: "SoftDeckSecurity", package: "SoftDeckSecurity"),
        ]),
        .testTarget(name: "SoftDeckActionsTests", dependencies: ["SoftDeckActions"]),
    ]
)
