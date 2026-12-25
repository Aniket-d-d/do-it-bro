// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "do-it-bro",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "DoItBro",
            path: "Sources/DoItBro",
            resources: [.process("Resources")]
        )
    ]
)
