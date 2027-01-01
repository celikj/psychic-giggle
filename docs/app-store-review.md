# App Store review notes

Two things App Review's automated checks rejected the first submission for, what
was actually wrong, and how to clear each one; then the notes for 1.2.

## 1. Terms of Use (EULA) link missing from the metadata

> The submission offers auto-renewable subscriptions but does not include a
> functional link to the Terms of Use (EULA) in the app's metadata.

This one is **metadata only — nothing in this repo needs to change.** The app
itself already satisfies guideline 3.1.2: the native paywall
(`ios/App/App/PaywallScreen.swift`) and Settings (`SettingsScreen.swift` in
`TaskLockKit`) both link Apple's standard EULA and the privacy policy from
`PaywallLinks` (`ios/App/App/PaywallText.swift`), next to the auto-renewal
disclosure. The reviewer's checker looks at App Store Connect, not the binary.

The app (Steadlock, formerly TaskLock) uses Apple's standard EULA, so take the App Description route:

1. App Store Connect → **Apps → Steadlock (formerly TaskLock) → the version pending review**.
2. In **Description**, append a line (the URL must be plain text — the
   Description field doesn't render links, and the checker wants a full URL):

   ```
   Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
   Privacy Policy: https://celikj.github.io/tasklock-legal/privacy-policy.html
   ```

3. While you're in there, confirm the Description also states, for each
   auto-renewable product: title, subscription length, and price. Guideline
   3.1.2 wants those in the metadata as well as on the paywall.
4. Fill in the **Privacy Policy URL** field on the same page if it's empty.
5. Save, then reply in Resolution Center that the Terms of Use link is now in
   the App Description.

If you ever switch to custom terms instead, put them in **App Information →
License Agreement → Edit → Custom License Agreement**, and this Description line
becomes optional. `PaywallLinks.termsOfUse` in `ios/App/App/PaywallText.swift`
has to point at the same document either way.

## 2. Family Controls entitlement missing from the submitted binary

> An automated analysis indicates the app uses one or more Screen Time APIs but
> the app has not been submitted with the Family Controls entitlement.

The entitlement request being approved is only step one — the rejection is about
the *binary that was uploaded*, and there was a real bug behind it.

### What was wrong

`ios/App/Shared/TaskLockShared.swift` was compiled into all three of the app,
the `TaskMonitor` extension **and the `TaskLockWidget` extension**, and it
imported `FamilyControls` / `ManagedSettings` under `#if canImport(...)`. On the
device SDK that condition is true, so the widget's binary linked two Screen Time
frameworks — while `TaskLockWidget.entitlements` (correctly) declared no
Family Controls entitlement, because the widget doesn't do any blocking.

Apple's analysis runs per binary. The app and the monitor extension were fine;
the widget was a Screen Time API user with no entitlement, which is exactly what
the automated scan flags.

The Screen Time helpers now live in `ios/App/Shared/TaskLockShield.swift`, which
only the app and `TaskMonitor` targets compile. `TaskLockShared.swift` — the
part the widget needs — is free of Screen Time imports and must stay that way.
(It is compiled into the app, every extension —
`ShieldConfig` included — and the `TaskLockTests` bundle. The rule is the same
for each of them.)

### What to do now

1. In [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list),
   confirm **Family Controls** is enabled under Capabilities for the App IDs
   that need it:
   - `com.celikj.tasklock` (the app)
   - `com.celikj.tasklock.TaskMonitor` (DeviceActivity monitor)
   - `com.celikj.tasklock.ShieldConfig` (shield UI — links ManagedSettings)
   - `com.celikj.tasklock.ShieldActions` (the shield's buttons — links ManagedSettings)

   `com.celikj.tasklock.TaskLockWidget` does **not** need it, and shouldn't have
   it. Automatic signing cannot enable a restricted capability for you; if it
   isn't ticked in the portal, the profile won't grant it.
2. Run the **iOS TestFlight** workflow with a bumped build number. It now fails
   before upload if any signed binary links a Screen Time framework without the
   entitlement.
3. Attach the new build to the version and reply in Resolution Center saying the
   build now ships the Family Controls entitlement.

### The two checks guarding this

| Check | Runs | Catches |
| --- | --- | --- |
| `npm run check:entitlements` | every CI run, no Xcode needed | a target compiling Screen Time code without the entitlement — the bug above |
| `scripts/verify-ipa-entitlements.sh <ipa>` | in the TestFlight workflow, before upload | the entitlement being dropped at signing time because a profile doesn't grant it |

The second one exists because a missing capability on the App ID doesn't fail
the build: `xcodebuild -exportArchive` re-signs with what the profile allows and
strips the rest, so the upload succeeds and App Review is the first to notice.
Run it locally against an export with:

```sh
scripts/verify-ipa-entitlements.sh ~/Library/Developer/Xcode/Archives/.../App.ipa
```

## 3. Version 1.2: what to tell App Review

1.2 makes Screen Time access and a choice of apps required to finish the first
run on an iPhone or iPad (#162). A Mac, and a device where Screen Time is
restricted or managed by another app, are let through. Guideline 5.1.1(iv) asks
apps not to force consent to unnecessary data access. The access is the app's
whole function, and the app sees no usage data: Family Controls hands it opaque
tokens only. That is why it is likely to pass, but say so up front.

Paste into App Store Connect → the 1.2 version → **App Review Information →
Notes**:

```
Steadlock locks the apps a user chooses until their tasks are done, using Apple's Family Controls (Screen Time) APIs. Screen Time access is the app's core function, so the first run asks for it and for a choice of apps before it finishes; nothing can be locked without them. The app never sees which apps are used or what is done in them: Family Controls gives it opaque tokens only, and all Screen Time data stays on the device. A user can revoke access at any time in Settings > Screen Time.

To review: allow Screen Time access, choose any app (for example Safari), add a task, and try to open the chosen app: it is shielded until the task is checked off in Steadlock.

"Prevent uninstall while blocking" (a Premium feature: a switch in Profile, also offered in the first run after subscribing) only applies while a lock is up, and can be turned off once apps are unlocked.
```

If App Review still rejects the requirement, the fallback is a "Continue without"
link on the first task's screen only (`OnboardingModel.accessRequired`); the
Screen Time screen can stay required.

## 4. Version 1.3: what to tell App Review

From 1.3 some new users have no free plan ([paywall test](paywall-test.md)). The points a
reviewer could raise, and the answer to each:

- **2.1 and 2.3.1, everything reviewable and nothing hidden.** Review devices run in the
  sandbox, where the reviewer may see either start. The notes describe both and the menu
  that switches between them.
- **2.3.2, paid parts named before download.** The description says that using the app may
  need Premium, and that eligible new subscribers get a trial.
- **3.1.2, nothing taken away and clear terms.** People from before 1.3 keep the free plan.
  The wall shows the trial's length, the price after it, the renewal and the links to the
  terms and the privacy policy, as the paywall already did, and it has Restore.
- **4.10, no charge for a built-in capability such as Screen Time itself.** Premium sells
  Steadlock's task-based locking, not the access. This is the point with the least certain
  outcome. If it is raised, set `"off"` in RevenueCat, say that every feature can then be
  reached without paying, and submit again: no new build is needed.
- **5.1.1, no payment for consent.** The Screen Time question comes before the wall and
  isn't rewarded.

Add this to the notes of section 3 (they still apply):

```
New in 1.3: new users start with a free trial. After setup (first task, choice of apps, Screen Time access) the Premium screen offers a yearly and a monthly subscription, each with a 7-day free trial for eligible new subscribers, a one-time lifetime purchase and Restore Purchases. We are comparing this with a version of the start that includes a limited free plan, so a new user sees one of the two. Users of earlier versions keep the free plan.

To see both in review: finish the setup, open Profile (the padlock button at the top right of every tab) and scroll to the bottom of that page. Hold the version line under the About row ("Steadlock 1.3.0") for two seconds, then choose "New user, needs Premium" or "New user, free plan". With "needs Premium" the Premium screen opens over the page, unless a sandbox purchase is active. This menu exists only in sandbox and TestFlight builds. On the Premium screen, "My tasks and data" at the bottom opens a page that ends with the same version line. A sandbox purchase of any plan opens the app.

If the App Store can't be reached or a purchase is waiting for approval, the Premium screen shows "Continue for now". When a trial or subscription ends, all blocked apps open and the user's tasks stay readable and exportable.

Also new in 1.3: a button on the shield, in the ShieldActions extension. On iOS 26.5 or later it says "Open Steadlock" and opens the app on today's list (ShieldActionResponse.openParentalControlsApp). On earlier versions it sends a local notification that opens the app when tapped, if the user allows notifications. Neither button removes or changes a restriction: the app stays shielded until the task is done.
```
