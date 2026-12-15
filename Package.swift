// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Glide", platforms: [.macOS(.v14)],
  targets: [
    .target(name: "Search"), .executableTarget(name: "Glide", dependencies: ["Search"]),
    .testTarget(name: "SearchTests", dependencies: ["Search"]),
  ])
