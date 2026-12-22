// swift-tools-version: 5.9
import PackageDescription

let package = Package(name: "Solstice", platforms: [.macOS(.v13)], targets: [
    .executableTarget(name: "Solstice", linkerSettings: [
        .linkedFramework("AVFoundation"),
        .linkedFramework("AudioToolbox"),
        .linkedFramework("EventKit")
    ]),
    .testTarget(name: "SolsticeTests", dependencies: ["Solstice"])
])
