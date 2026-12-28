// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SneckKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SneckKit", targets: ["SneckCore", "SneckSystem", "SneckSwitches"]),
        .library(name: "SneckHelperProtocol", targets: ["SneckHelperProtocol"]),
    ],
    targets: [
        // Protocols, store and preferences. No system calls.
        .target(name: "SneckCore"),
        // Objective-C wrappers around private frameworks, loaded at run time.
        .target(name: "SneckBridge"),
        // Shared by the app and the privileged helper.
        .target(name: "SneckHelperProtocol"),
        .target(name: "SneckSystem", dependencies: ["SneckCore", "SneckBridge", "SneckHelperProtocol"]),
        .target(name: "SneckSwitches", dependencies: ["SneckCore", "SneckSystem"]),
        .testTarget(name: "SneckCoreTests", dependencies: ["SneckCore"]),
        .testTarget(name: "SneckSwitchesTests", dependencies: ["SneckSwitches", "SneckHelperProtocol"]),
    ],
    swiftLanguageModes: [.v6]
)
