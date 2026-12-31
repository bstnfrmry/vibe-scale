// swift-tools-version: 6.0
import PackageDescription

let package = Package(name: "ScaleCore", platforms: [.iOS("26.0"), .macOS(.v15)],
                      products: [.library(name: "ScaleCore", targets: ["ScaleCore"])],
                      targets: [.target(name: "ScaleCore"), .testTarget(name: "ScaleCoreTests", dependencies: ["ScaleCore"])],
                      swiftLanguageModes: [.v5])
