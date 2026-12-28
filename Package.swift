// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PinoutKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "PinoutKit", targets: ["PinoutKit"]),
        .executable(name: "pinout", targets: ["pinout"])
    ],
    targets: [
        .target(name: "CPectin"), // the driver's request format, a copy of Pectin's drivers/gpio/RP1IO.h
        .target(name: "PinoutKit", dependencies: ["CPectin"]),
        .executableTarget(name: "pinout", dependencies: ["PinoutKit"]),

        // Code for a certain display or sensor belongs to the examples, not to the library.
        .target(name: "EPaper", dependencies: ["PinoutKit"], path: "Examples/EPaper"),
        .executableTarget(name: "hello", dependencies: ["EPaper"], path: "Examples/Hello"),
        .executableTarget(name: "jam", dependencies: ["EPaper"], path: "Examples/Jam"),
        .executableTarget(name: "scan", dependencies: ["PinoutKit"], path: "Examples/Scan"),
        .executableTarget(name: "berries", dependencies: ["PinoutKit"], path: "Examples/Berries"),
        .executableTarget(name: "simon", dependencies: ["PinoutKit"], path: "Examples/Simon"),
        .executableTarget(name: "tilt", dependencies: ["PinoutKit"], path: "Examples/Tilt"),
        .executableTarget(name: "card", dependencies: ["PinoutKit"], path: "Examples/Card"),

        .testTarget(name: "PinoutKitTests", dependencies: ["PinoutKit"]),
        .testTarget(name: "ExampleTests", dependencies: ["PinoutKit", "EPaper", "berries", "simon", "tilt", "card"])
    ]
)
