// swift-tools-version: 6.0
import PackageDescription

// SwiftPM links with the oldest macOS we support as the SDK, and macOS then gives the app the controls of that year.
let look = ["-Xlinker", "-platform_version", "-Xlinker", "macos", "-Xlinker", "14.0", "-Xlinker", "27.0"]

let package = Package(
    name: "PomoMac",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "PomoMac", targets: ["PomoMac"])],
    dependencies: [
        .package(path: "../shared"),
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.0"),
    ],
    targets: [
        .target(name: "PomoMacKit", dependencies: [
            .product(name: "PomoUI", package: "shared"),
            .product(name: "Sparkle", package: "Sparkle"),
        ]),
        .executableTarget(name: "PomoMac", dependencies: ["PomoMacKit"],
                          linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"] + look)]),
        // Runs the real scenes and sends them keys, for the tests only. scripts/bundle.sh leaves it out of the app.
        .executableTarget(name: "PomoDrive", dependencies: ["PomoMacKit", .product(name: "PomoUI", package: "shared")],
                          linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path"] + look)]),
        .testTarget(name: "PomoMacKitTests", dependencies: ["PomoMacKit", "PomoDrive"]),
    ]
)
