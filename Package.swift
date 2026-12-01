// swift-tools-version: 5.9
import PackageDescription

#if os(macOS)
let platformExcludes: [String] = []
#else
let platformExcludes = ["OriginalTrackpad"]
#endif

let package = Package(
    name: "DS4Predictive",
    platforms: [.macOS(.v13)],
    products: [.library(name: "PredictiveCore", targets: ["PredictiveCore"]), .executable(name: "DS4Predictive", targets: ["DS4Predictive"])],
    targets: [
        .target(name: "PredictiveCore"),
        .executableTarget(name: "DS4Predictive", dependencies: ["PredictiveCore"], exclude: platformExcludes, resources: [.process("Resources")]),
        .testTarget(name: "PredictiveCoreTests", dependencies: ["PredictiveCore"])
    ]
)
