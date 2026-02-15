// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "HankoAuthSwift",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "HankoAuthSwift", targets: ["HankoAuthSwift"]),
    ],
    targets: [
        .target(
            name: "HankoAuthSwift",
            path: "Sources/HankoAuthSwift"
        ),
        .testTarget(
            name: "HankoAuthSwiftTests",
            dependencies: ["HankoAuthSwift"]
        ),
    ]
)
