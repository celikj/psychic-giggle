// swift-tools-version: 5.9
import PackageDescription

// Hand-edited for P3-08 (commit 1): the web build is gone, so `npx cap sync
// ios` no longer runs and the npm plugin packages it wired in here are
// deleted from package.json. Only the Capacitor base remains, which the app
// target still links until P3-08's next commit removes Capacitor and this
// whole package with it.
let package = Package(
    name: "CapApp-SPM",
    platforms: [.iOS(.v17)],
    products: [
        .library(
            name: "CapApp-SPM",
            targets: ["CapApp-SPM"])
    ],
    dependencies: [
        .package(url: "https://github.com/ionic-team/capacitor-swift-pm.git", exact: "8.4.3")
    ],
    targets: [
        .target(
            name: "CapApp-SPM",
            dependencies: [
                .product(name: "Capacitor", package: "capacitor-swift-pm"),
                .product(name: "Cordova", package: "capacitor-swift-pm")
            ]
        )
    ]
)
