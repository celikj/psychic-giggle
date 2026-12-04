// swift-tools-version: 5.9
import PackageDescription

// A local Capacitor plugin, installed through package.json ("file:") so that
// `npx cap sync ios` adds it to CapApp-SPM and registers it by itself
// (packageClassList). That keeps it out of App.xcodeproj/project.pbxproj.
// The package name must match what the Capacitor CLI derives from the npm
// name "@tasklock/build-info": TasklockBuildInfo.
let package = Package(
    name: "TasklockBuildInfo",
    platforms: [.iOS(.v17)],
    products: [
        .library(
            name: "TasklockBuildInfo",
            targets: ["BuildInfoPlugin"])
    ],
    dependencies: [
        .package(url: "https://github.com/ionic-team/capacitor-swift-pm.git", from: "8.0.0")
    ],
    targets: [
        .target(
            name: "BuildInfoPlugin",
            dependencies: [
                .product(name: "Capacitor", package: "capacitor-swift-pm"),
                .product(name: "Cordova", package: "capacitor-swift-pm")
            ],
            path: "ios/Sources/BuildInfoPlugin")
    ]
)
