// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MonsterCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "MonsterCore", targets: ["MonsterCore"])],
    targets: [
        .target(name: "MonsterCore"),
        // Plays one battle and prints it as JSON, for tools/make_demo.py.
        .executableTarget(name: "DemoBattle", dependencies: ["MonsterCore"]),
        .testTarget(name: "MonsterCoreTests", dependencies: ["MonsterCore"]),
    ]
)
