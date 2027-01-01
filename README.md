# Steadlock

Steadlock (formerly TaskLock) blocks distracting apps until your tasks are actually done — enforced
with Apple's Screen Time framework, not a timer you can just dismiss.

The app was renamed from TaskLock to Steadlock (roadmap decision D6). The name
users see comes from one constant, `AppBrand.displayName`; internal
identifiers (bundle IDs, the App Group, storage keys, type and target names
such as `TaskLockKit`) keep "tasklock".

Mark a to-do or daily routine as **Locking**, and the apps you choose stay
blocked system-wide until it's checked off. Timed routines lock apps from a
specific time (e.g. 9 PM until you've brushed your teeth). An optional
barcode-scan requirement means a routine can't be marked done without proof.

## Features

- Locking to-dos and daily routines, with per-day streaks
- Plain habit tracking (no blocking) for lighter-weight goals
- Focus Sessions and Scheduled Blocks for time-boxed locking
- Strict Mode, and a once-a-day Emergency Pass for real emergencies
- Home screen widget with today's lock status
- Premium, with a free trial, a subscription or a one-time purchase; whether there is a free plan as well depends on the user's group ([`docs/paywall-test.md`](docs/paywall-test.md))

## Architecture

Steadlock is a native SwiftUI app (iOS 17+).

- **App** (`ios/App/App`): the SwiftUI screens' UIKit glue — the app delegate,
  the shell's root view controller with a native tab bar, the Screen Time
  bridge, and the paywall, onboarding and scanner covers. The screens and
  their view models live in the **`TaskLockKit`** local Swift package
  (`ios/App/TaskLockKit`), which also holds every persisted-state model and
  the pure logic (lock state, streaks, shields, reminders, telemetry).
- **Screen Time**: Apple's Family Controls / DeviceActivity / ManagedSettings
  frameworks, plus five app extensions — a custom Shield UI
  (`ShieldConfig`), what its buttons do (`ShieldActions`), the screen time
  report (`ScreenTimeReport`), a DeviceActivity monitor that re-applies blocks even if
  the app is never opened (`TaskMonitor`), and a WidgetKit home screen widget
  (`TaskLockWidget`) — sharing state through an App Group.
- **Persisted state**: `UserDefaults` keys prefixed `tl_` (the historical
  `CapacitorStorage.` prefix is kept; the names never change). `PersistedStore`
  in `TaskLockKit` is the one writer; the JSON formats of the React era are
  pinned by the fixtures under `src/lib/__fixtures__/`, which the XCTest
  suite reads from the checkout.
- **Subscriptions**: RevenueCat (configured natively, once per process).
  **Analytics**: Aptabase (anonymous) and PostHog (per install, EU), only
  through `Telemetry` in `TaskLockKit` (event table in `docs/telemetry.md`).
- **CI** (`.github/workflows/ci.yml`): the Node script suites under
  `scripts/` (Vitest), the App Store metadata and Family Controls entitlement
  checks, XCTest for the shared Swift code on an iOS simulator, and an
  unsigned Release compile; cloud-signed TestFlight builds via GitHub Actions.

## Stack

Swift · SwiftUI · Family Controls · DeviceActivity · ManagedSettings ·
WidgetKit · VisionKit · RevenueCat · Aptabase · PostHog

## Build and run

1. Open `ios/App/App.xcodeproj` in Xcode 26.4 or later (the project needs the
   iOS 26 SDK for the widget's `IntentModes`, and the 26.4 SDK for one Screen
   Time error code, `ScreenTimeAccess.swift`).
2. Pick the **App** scheme, select a development team in the App target's
   signing settings, and run on an **iPhone** — the Screen Time frameworks
   the app and its extensions use need a real device; the simulator SDK does
   not ship them.
3. `npm ci` is only needed for the script checks and tests (`npm test`,
   `npm run check:entitlements`, `npm run check:metadata`).

## App Store

See [docs/app-store-review.md](docs/app-store-review.md) for the review
checklist: the Family Controls entitlement each target needs, and the
subscription metadata App Review requires. The product page text lives in
`docs/app-store/metadata/`, one folder per locale.

## Signing an IPA for a device

The **Sign IPA** workflow (`.github/workflows/sign-ipa.yml`) re-signs any
`.ipa` and publishes it for over-the-air install, so a device can be
provisioned with no Mac, Xcode or iTunes involved.

It needs no signing secrets and creates no certificates. The app is wrapped in
an `.xcarchive` and handed to `xcodebuild -exportArchive` with automatic
signing — the same mechanism the TestFlight workflow uses on the real app.
Xcode fetches a **cloud-managed** certificate, whose private key Apple holds
rather than the build machine, so any runner can retrieve it. The App Store
Connect API key already in the repo (`APPSTORE_KEY_ID`, `APPSTORE_ISSUER_ID`,
`APPSTORE_PRIVATE_KEY`, `APPLE_TEAM_ID`) is all the authentication involved.

An earlier version had fastlane issue a certificate on each run instead. That
cannot work: a fresh runner can never reuse an existing certificate, because
the private key died with the machine that made it, and Apple caps how many
can exist — so it failed permanently after two runs, and revoking certificates
only ever bought one more.

Run it from **Actions → Sign IPA → Run workflow**:

| Input | Meaning |
| --- | --- |
| `ipa_url` | Direct download URL of the IPA. Blank uses `app.ipa` from the repo root. |
| `bundle_id` | What to sign under. Blank derives `com.<owner>.<app name>`. |
| `udid` | A device UDID to register first. Blank uses whatever devices the account already has. |

The bundle id is rewritten before signing, because bundle ids are globally
unique across all Apple developers — a third-party app's own id belongs to
whoever built it and can't be registered here.

**A device UDID can't be automated.** No API can discover a phone's UDID; it
is read off the device once and passed via `udid`, after which the device
stays registered.

The job summary prints an `itms-services://` link — open it in Safari on a
registered device, then trust the certificate under Settings → General → VPN
& Device Management.

The IPA and its manifest publish as **public** release assets, because iOS
fetches both itself with no credentials. Delete the release once installed.
