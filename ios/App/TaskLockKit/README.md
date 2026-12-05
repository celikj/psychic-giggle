# TaskLockKit

The app's own Swift code for its persisted data (roadmap P2-02a, ADR 0001
sections 2, 3 and 6). A local package next to `App.xcodeproj`.

- `PersistedStore` (P2-02b) is the one writer of every `tl_*` key. The app's
  `Store` plugin (`ios/App/App/StorePlugin.swift`) hands it the web layer's
  reads and writes, text in and text out; native code uses its typed
  `value`, `write`, `update` and `updateList`, which refuse to replace a list
  or value they could not fully read. `reset` is "Clear data": the `tl_` keys
  and nothing else. It keeps no copy: every read goes to `UserDefaults`.
- `PreferencesStore` is the store Capacitor Preferences uses on iOS:
  `UserDefaults.standard`, keys prefixed `CapacitorStorage.`, string values.
  `PersistedStore` writes through it, so the data stays where and as it was.
- `StoredKey` lists every persisted key, and the models in `Items.swift`,
  `Models.swift`, `PageSession.swift` and `Monetization.swift` are what the keys hold. Each decodes
  the JSON the web layer writes and encodes it back so the web layer can read
  it unchanged.
- `StoredJSON` reads and writes the JSON text, with the leniency helpers the
  models share.

## Rules

- **Never name a type after one in an Apple framework the app uses.**
  StoreKit has `AppStore` (the app calls `AppStore.requestReview(in:)`), so
  the store is `PersistedStore`: a file importing both would not compile.
  `PersistedStoreTests.swift` imports both to keep it that way.

- **Never import FamilyControls, ManagedSettings, ManagedSettingsUI or
  DeviceActivity** in `Sources/`. `scripts/check-screentime-entitlements.mjs`
  fails on it: a target that links a Screen Time framework needs the Family
  Controls entitlement, and this package is linked into test bundles.
- **Never import Capacitor.** The app owns the bridge.
- **Key names never change** (decision D16), and `StoredKey` must list exactly
  the `tl_` keys of `src/`. `src/lib/storedFixtures.test.ts` compares them.

## Tests and fixtures

The tests are not a test target here. They are in the `TaskLockTests` bundle
in `App.xcodeproj` (`ios/App/TaskLockTests`), which CI runs on an iOS
simulator, and they read the fixtures under `Tests/Fixtures` from the
checkout: one file per key, named after it, holding the text exactly as the
web layer stores it. The Vitest suites read the same files and check that the
web layer accepts each of them, so a fixture is a value both layers agree on.
