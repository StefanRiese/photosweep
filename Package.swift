// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PhotoSweep",
    platforms: [.macOS(.v15)],
    targets: [
        // Grouping, suggestions and marking. Has no Mac dependencies, so it is testable on Linux too.
        .target(name: "SweepCore"),
        .testTarget(name: "SweepCoreTests", dependencies: ["SweepCore"]),
    ]
)

#if os(macOS)
package.targets += [
    .executableTarget(
        name: "PhotoSweep",
        dependencies: ["SweepCore"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .testTarget(
        name: "PhotoSweepTests",
        dependencies: ["PhotoSweep", "SweepCore"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
]
#endif
