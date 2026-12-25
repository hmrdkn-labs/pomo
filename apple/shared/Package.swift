// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PomoUI",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "PomoUI", targets: ["PomoUI"]),
        .library(name: "PomoPhone", targets: ["PomoPhone"]),
    ],
    targets: [
        .target(name: "PomoUI"),
        // The iPhone's screens. They compile on the Mac too, so they can be drawn there.
        .target(name: "PomoPhone", dependencies: ["PomoUI"]),
        .testTarget(name: "PomoUITests", dependencies: ["PomoUI"]),
        .testTarget(name: "PomoPhoneTests", dependencies: ["PomoPhone"]),
    ]
)
