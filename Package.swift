// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MultiTaskMaster",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "MultiTaskMaster", path: ".",
                          exclude: ["docs", "scripts", "README.md"],
                          sources: ["Sources"], resources: [.copy("assets")])
    ]
)
