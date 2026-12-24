// swift-tools-version: 5.9
import PackageDescription

// TaskLock's own Swift code for its persisted data (roadmap P2-02a, ADR 0001
// sections 3 and 6). A local package next to the Xcode project that uses it.
//
// Rules for everything under Sources/:
// - Never import FamilyControls, ManagedSettings, ManagedSettingsUI or
//   DeviceActivity. The scripts/check-screentime-entitlements.mjs check reads
//   these files for exactly that, because it can only see the project file's
//   targets. A target that links a Screen Time framework needs the Family
//   Controls entitlement, and this package is linked into test bundles.
// - Never import Capacitor. The app owns the bridge.
//
// The tests are not a test target here: they live in the TaskLockTests bundle
// in App.xcodeproj, which runs on an iOS simulator in CI. The fixtures under
// Tests/ are read from the checkout by that bundle and by the Vitest suites.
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
