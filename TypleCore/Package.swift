// swift-tools-version:5.9
import PackageDescription

// The rules Typle shares with the web app (typle-r's src/lib, src/core before v2.50.0), with no UI. The iPad app
// depends on it; it also builds on macOS and Linux so `swift test` runs without a simulator.
let package = Package(
  name: "TypleCore",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [.library(name: "TypleCore", targets: ["TypleCore"])],
  targets: [
    .target(name: "TypleCore", resources: [
      .copy("Resources/catalog.json"),
      .copy("Resources/romaji.json"),
    ]),
    .testTarget(name: "TypleCoreTests", dependencies: ["TypleCore"], resources: [
      // Copies of typle-r's tests/fixtures, which tests/strings.test.cjs compares with typle-r (TYPLE_R).
      .copy("Fixtures"),
    ]),
  ]
)
