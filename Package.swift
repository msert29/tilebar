// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Tilebar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "TilebarCore",
            targets: ["TilebarCore"]
        ),
        .executable(
            name: "Tilebar",
            targets: ["TilebarApp"]
        )
    ],
    targets: [
        .target(
            name: "TilebarCore",
            dependencies: [],
            path: "Sources/TilebarCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("EventKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreWLAN"),
                .linkedFramework("CoreLocation"),
                .linkedFramework("Photos"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Contacts"),
                .linkedFramework("Security"),
                .linkedFramework("Carbon")
            ]
        ),
        .executableTarget(
            name: "TilebarApp",
            dependencies: ["TilebarCore"],
            path: "Sources/TilebarApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Photos"),
                .linkedFramework("EventKit")
            ]
        ),
        .testTarget(
            name: "TilebarTests",
            dependencies: ["TilebarCore"],
            path: "Tests/TilebarTests"
        )
    ]
)
