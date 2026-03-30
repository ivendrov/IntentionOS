// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "IntentionOS",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "IntentionOS", targets: ["IntentionOS"])
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", from: "1.2.0")
    ],
    targets: [
        .executableTarget(
            name: "IntentionOS",
            dependencies: ["SwiftTerm"],
            path: "Sources"
        )
    ]
)
