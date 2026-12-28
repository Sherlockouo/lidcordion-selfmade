// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LidcordionSelfMade",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LidcordionSelfMade", targets: ["LidcordionSelfMade"])
    ],
    targets: [
        .executableTarget(
            name: "LidcordionSelfMade",
            path: "Sources/LidcordionSelfMade"
        )
    ]
)
