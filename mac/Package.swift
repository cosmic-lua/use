// swift-tools-version: 6.0
import PackageDescription

let settings: [SwiftSetting] = [.swiftLanguageMode(.v5), .enableUpcomingFeature("BareSlashRegexLiterals")]
let package = Package(
  name: "use",
  platforms: [.macOS(.v15)],
  targets: [
    // The machine, its messages and the arithmetic of the columns, without a user interface.
    .target(name: "Host", swiftSettings: settings),
    // The windows.
    .target(name: "Desk", dependencies: ["Host"], swiftSettings: settings),
    // The app.
    .executableTarget(name: "use", dependencies: ["Desk", "Host"], swiftSettings: settings),
    // The tests, which use the windows without a person (cmd/mac/main.tl).
    .executableTarget(name: "check", dependencies: ["Desk", "Host"], swiftSettings: settings),
  ]
)
