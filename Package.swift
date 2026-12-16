// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Glide", platforms: [.macOS(.v14)],
  targets: [
    .target(name: "Search"), .target(name: "MailIndex"),
    .executableTarget(name: "Glide", dependencies: ["Search", "MailIndex"]),
    .testTarget(name: "MailIndexTests", dependencies: ["MailIndex"]),
    .testTarget(name: "SearchTests", dependencies: ["Search"]),
  ])
