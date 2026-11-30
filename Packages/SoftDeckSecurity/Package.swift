// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SoftDeckSecurity",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SoftDeckSecurity", targets: ["SoftDeckSecurity"]),
        .executable(name: "softdeck-plugin", targets: ["SoftDeckPluginTool"]),
    ],
    dependencies: [.package(path: "../SoftDeckModels")],
    targets: [
        .target(name: "SoftDeckSecurity", dependencies: [.product(name: "SoftDeckModels", package: "SoftDeckModels")]),
        .executableTarget(
            name: "SoftDeckPluginTool",
            dependencies: ["SoftDeckSecurity", .product(name: "SoftDeckModels", package: "SoftDeckModels")]
        ),
        .testTarget(name: "SoftDeckSecurityTests", dependencies: ["SoftDeckSecurity"]),
    ]
)
