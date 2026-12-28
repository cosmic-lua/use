// swift-tools-version: 6.0
import PackageDescription

let package = Package(name: "trial", platforms: [.macOS(.v15)], targets: [.executableTarget(name: "trial", swiftSettings: [.swiftLanguageMode(.v5)])])
