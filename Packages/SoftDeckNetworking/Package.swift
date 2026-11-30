// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SoftDeckNetworking",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SoftDeckNetworking", targets: ["SoftDeckNetworking"])],
    dependencies: [.package(path: "../SoftDeckModels"), .package(path: "../SoftDeckSecurity")],
    targets: [
        .target(
            name: "SoftDeckNetworking",
            dependencies: [
                .product(name: "SoftDeckModels", package: "SoftDeckModels"),
                .product(name: "SoftDeckSecurity", package: "SoftDeckSecurity"),
            ]
        ),
        .testTarget(
            name: "SoftDeckNetworkingTests", dependencies: ["SoftDeckNetworking"], resources: [.copy("Fixtures")]
        ),
    ]
)
