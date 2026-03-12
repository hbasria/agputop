// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "agputop",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "agputop",
            path: "Sources/agputop",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation")
            ]
        )
    ]
)
