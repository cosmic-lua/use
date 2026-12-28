// swift-tools-version: 6.0
import Foundation
import PackageDescription

let settings: [SwiftSetting] = [.swiftLanguageMode(.v5), .enableUpcomingFeature("BareSlashRegexLiterals")]
let package = Package(
  name: "use",
  platforms: [.macOS(.v15), .iOS(.v18)],
  products: [.library(name: "Host", targets: ["Host"])],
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
// The machine in the app's own process. Its library comes from a build of cosmic (cmd/ios/main.tl).
if FileManager.default.fileExists(atPath: Context.packageDirectory + "/CosmicHost.xcframework") {
  package.targets += [.binaryTarget(name: "CosmicHost", path: "CosmicHost.xcframework"), .target(name: "Inside", dependencies: ["CosmicHost", "Host"], swiftSettings: settings), .executableTarget(name: "probe", dependencies: ["Inside", "Host"], swiftSettings: settings)]
  package.products.append(.library(name: "Inside", targets: ["Inside"]))
}
