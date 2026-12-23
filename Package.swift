// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PinoutKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "PinoutKit", targets: ["PinoutKit"]),
        .library(name: "EPaper", targets: ["EPaper"]),
        .library(name: "LCDHat", targets: ["LCDHat"]),
        .executable(name: "pinout", targets: ["pinout"])
    ],
    targets: [
        .target(name: "CPectin"), // the driver's request format, a copy of Pectin's drivers/gpio/RP1IO.h
        .target(name: "PinoutKit", dependencies: ["CPectin"]),
        .target(name: "EPaper", dependencies: ["PinoutKit"]),
        .target(name: "LCDHat", dependencies: ["PinoutKit"]),
        .executableTarget(name: "pinout", dependencies: ["PinoutKit"]),
        .executableTarget(name: "hello", dependencies: ["EPaper"], path: "Examples/Hello"),
        .executableTarget(name: "scan", dependencies: ["PinoutKit"], path: "Examples/Scan"),
        .executableTarget(name: "jam", dependencies: ["EPaper"], path: "Examples/Jam"),
        .executableTarget(name: "berries", dependencies: ["LCDHat"], path: "Examples/Berries"),
        .testTarget(name: "PinoutKitTests", dependencies: ["PinoutKit", "EPaper", "LCDHat", "berries"])
    ]
)
