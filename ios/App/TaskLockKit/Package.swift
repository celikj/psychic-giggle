// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TaskLockKit",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "TaskLockKit", targets: ["TaskLockKit"])
    ],
    targets: [
        .target(name: "TaskLockKit", path: "Sources/TaskLockKit", resources: [.process("Resources")])
    ]
)
