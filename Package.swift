// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "Brewlane", platforms: [.macOS(.v14)],
    products: [.executable(name: "Brewlane", targets: ["Brewlane"])],
    targets: [.target(name: "BrewlaneCore"), .executableTarget(name: "Brewlane", dependencies: ["BrewlaneCore"]), .testTarget(name: "BrewlaneCoreTests", dependencies: ["BrewlaneCore"])]
)
