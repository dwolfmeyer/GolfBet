// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GolfBetCore",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "GolfBetCore",
            targets: ["GolfBetCore"]
        )
    ],
    targets: [
        .target(
            name: "GolfBetCore",
            dependencies: []
        ),
        .testTarget(
            name: "GolfBetCoreTests",
            dependencies: ["GolfBetCore"]
        )
    ]
)
