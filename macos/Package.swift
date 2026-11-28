// swift-tools-version: 5.9
import PackageDescription
import Foundation

let packageDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let rustStaticLib = "\(packageDir)/../core/target/release/libnikon_pill_core.a"

let package = Package(
    name: "NikonPill",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "NikonPill", targets: ["NikonPill"])
    ],
    targets: [
        .systemLibrary(
            name: "CNikonPillCore",
            path: "Sources/CNikonPillCore"
        ),
        .executableTarget(
            name: "NikonPill",
            dependencies: ["CNikonPillCore"],
            path: "Sources/NikonPill",
            linkerSettings: [
                .unsafeFlags([rustStaticLib])
            ]
        )
    ]
)
