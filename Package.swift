// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "EnvFileClaimKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9)
    ],
    products: [
        .library(name: "EnvFileClaimKit", targets: ["EnvFileClaimKit"]),
        .executable(name: "EnvFileClaimDemo", targets: ["EnvFileClaimDemo"])
    ],
    targets: [
        .target(name: "EnvFileClaimKit"),
        .executableTarget(name: "EnvFileClaimDemo", dependencies: ["EnvFileClaimKit"]),
        .testTarget(name: "EnvFileClaimKitTests", dependencies: ["EnvFileClaimKit"],
                    resources: [.copy("Blind"), .copy("Oracle")])
    ],
    swiftLanguageModes: [.v6]
)
