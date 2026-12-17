// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Lauda",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
    ],
    products: [
        .executable(name: "Lauda", targets: ["Lauda"]),
        .library(name: "LaudaCore", targets: ["LaudaCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-markdown.git", from: "0.5.0"),
    ],
    targets: [
        .executableTarget(
            name: "Lauda",
            dependencies: ["LaudaCore"],
            path: "Sources/Lauda"
        ),
        .target(
            name: "LaudaCore",
            dependencies: [
                .product(name: "Markdown", package: "swift-markdown"),
            ],
            path: "Sources/LaudaCore",
            resources: [
                .copy("Preview/preview.css"),
                .copy("Preview/preview.js"),
                .copy("Preview/LaudaWordmark.woff"),
                .copy("Preview/Newsreader-OFL.txt"),
            ]
        ),
        .testTarget(
            name: "LaudaTests",
            dependencies: ["Lauda", "LaudaCore"],
            path: "Tests/LaudaTests"
        ),
    ]
)
