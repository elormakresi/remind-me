// swift-tools-version: 5.8
import PackageDescription

let package = Package(
    name: "RemindMe",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(name: "RemindMe", targets: ["RemindMe"])
    ],
    targets: [
        .target(name: "RemindMe"),
        .testTarget(name: "RemindMeTests", dependencies: ["RemindMe"])
    ]
)
