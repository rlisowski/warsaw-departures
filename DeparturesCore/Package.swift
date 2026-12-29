// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DeparturesCore",
    platforms: [.watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "DeparturesCore", targets: ["DeparturesCore"])],
    targets: [
        .target(name: "DeparturesCore"),
        .testTarget(name: "DeparturesCoreTests", dependencies: ["DeparturesCore"], resources: [.copy("Fixtures")]),
    ]
)
