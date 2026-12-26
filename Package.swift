// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DiscoBar",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "DiscoBar", path: "Sources/DiscoBar"),
        .testTarget(name: "DiscoBarTests", dependencies: ["DiscoBar"], path: "Tests/DiscoBarTests")
    ]
)
