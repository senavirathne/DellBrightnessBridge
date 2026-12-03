// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DellBrightnessBridge",
    platforms: [.macOS(.v12)],
    targets: [
        .target(name: "BrightnessCore"),
        .executableTarget(name: "dellbrightnessd", dependencies: ["BrightnessCore"]),
        .testTarget(name: "BrightnessCoreTests", dependencies: ["BrightnessCore"]),
    ]
)
