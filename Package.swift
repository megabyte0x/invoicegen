// swift-tools-version: 5.10
import PackageDescription

/// The strictest checking there is short of the Swift 6 language mode, which compilers before
/// Swift 6 do not have. This package builds with Swift 5.10 and later.
let swiftSettings: [SwiftSetting] = [
    .enableExperimentalFeature("StrictConcurrency")
]

let package = Package(
    name: "InvoiceGen",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "InvoiceCore", targets: ["InvoiceCore"]),
        .executable(name: "InvoiceGen", targets: ["InvoiceGenApp"])
    ],
    targets: [
        .target(name: "InvoiceCore", swiftSettings: swiftSettings),
        .executableTarget(
            name: "InvoiceGenApp",
            dependencies: ["InvoiceCore"],
            path: "Sources/InvoiceGenApp",
            resources: [
                .process("Resources")
            ],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "InvoiceCoreTests",
            dependencies: ["InvoiceCore"]
        ),
        .testTarget(
            name: "InvoiceGenAppTests",
            dependencies: ["InvoiceCore", "InvoiceGenApp"]
        )
    ]
)
