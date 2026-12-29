// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "Charge80",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Charge80", targets: ["Charge80"])],
    targets: [
        .executableTarget(name: "Charge80"),
        .testTarget(name: "Charge80Tests", dependencies: ["Charge80"])
    ]
)
