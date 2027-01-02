# Counting installs from TikTok, Meta and ChatGPT ads

TikTok and Meta sell iPhone install ads only for apps that can report installs.
This page says how the app does it, what leaves the device, and how to turn it
on. It is **off** in every build made without the `TENJIN_SDK_KEY` secret: no
prompt, no request, no conversion value, and a privacy manifest that says the
app does not track.

## How it works

Two independent paths:

1. **Apple's own report (everyone, no permission).** The app tells iOS how far a
   new install got: a conversion value of 0 to 3. If an ad led to the install,
   iOS itself sends the ad network a report that names no person or device, days
   later (SKAdNetwork; iOS mirrors the call into AdAttributionKit). The app is the only
   code that sets the value.
2. **Tenjin, an attribution partner (only after "Allow").** After iOS's tracking
   prompt was answered with Allow, the app sends the events below to Tenjin, and
   Tenjin passes them to Meta, TikTok and OpenAI (ads in ChatGPT).

| Event | Conversion value | Coarse | When |
| --- | --- | --- | --- |
| `install` | 0 | low | the first launch of a new install |
| `setup_finished` | 1 | low | first-run setup was finished |
| `trial_started` | 2 | medium | the App Store confirmed a trial |
| `purchase` | 3 | high | the App Store confirmed a purchase, or this install's trial became paid (seen the next time the app is open) |

A request to Tenjin holds these fields and no other:

| Field | What |
| --- | --- |
| `api_key` | Tenjin's key for the app, public like the other client keys |
| `analytics_installation_id` | a random identifier made for this purpose, linked to no other identifier in the app |
| `advertising_id`, `developer_device_id` | Apple's advertising identifier and vendor identifier |
| `bundle_id`, `platform`, `os_version`, `sdk_version` | the app, `ios`, the iOS version, `server` (what Tenjin's API asks for) |
| `event`, `tracking_status` | the event's name (absent for the install and for a purchase with a price) and `3`, iOS's code for "allowed" |
| `product_id`, `price`, `currency`, `quantity` | only for a real purchase: which Premium plan, its App Store price, the currency and `1` |

Like any server, Tenjin sees the connection's IP address.

**Never sent:** anything about Screen Time, blocks, blocked apps, tasks, dailies or
schedules, the setup answers, or how often or how long the app is used.
`scripts/ad-measurement.test.mjs` and `AdMeasurementTests` fail when an event, a
field, a caller or an ad framework is added.

## Purchases, and why no receipt is sent

A purchase goes to Tenjin's purchase address (`v0/purchase`), the other events to
`v0/event`. The app keeps the plan and price when the purchase or trial starts, so that a
trial that becomes paid is reported with them. Sandbox and TestFlight purchases go out as
the plain `purchase` event without a price, so that they never count as revenue.

Tenjin's web API documents no receipt field and shows purchases without one. The app
reports a purchase only after RevenueCat has confirmed it with Apple, so a second check
would add nothing. That also means: **no App Store shared secret is needed in Tenjin**, and
Tenjin's setting that counts purchases without a receipt as revenue has to be on.

RevenueCat can send purchases to Tenjin itself, renewals included. It is not used, because
it needs Apple's advertising identifier, and RevenueCat's documentation says a device
identifier can't be changed once it is set. Renewals would then still be passed on after
a user takes the permission back. Renewals are therefore not in Tenjin; RevenueCat has them.

## Apple's rule for Screen Time apps

The Apple Developer Program License Agreement forbids using or sharing device or
usage data received through the Family Controls framework for advertising or
advertising measurement. Nothing the app learns from that framework, and nothing
derived from it, may ever be added to the events or the fields above.

## Why this way

Checked on 2026-12-30, from the companies' own pages unless noted.

| | One partner (chosen) | Meta's SDK and TikTok's SDK | Apple's reports alone |
| --- | --- | --- | --- |
| Install ads on both | yes | yes | not shown: both platforms' guides want an SDK or a partner |
| Tracking prompt | for path 2 | for the SDKs' data | none |
| Cost | free up to 2,000 ad installs a month, then 0.04 USD each | free | free |
| Code added | none from others | two SDKs | none |
| Who sets the conversion value | the app | one of the two SDKs, the other's switched off | the app |

- **Tenjin over the others:** its free plan has no end date and covers paid ads.
  AppsFlyer's free conversions end after 12 months, and Singular's free plan is
  15,000 conversions in all. It is a listed partner of both platforms by its own
  documentation.
- **Its web API over its SDK:** current versions of the SDK add session counts and
  the time spent in the app to every request, and capture the link the app was
  opened with. The API (`v0/event`) takes only the fields above. Tenjin documents it
  for servers; the app calls it directly, which has **not been tried on a live
  account yet**.

## Who is asked, and when

Only a new install, once, within seven days. iOS shows its own prompt; the app has no
screen before it. An install that predates the feature, and the replayed intro, are
never asked. The moments, in order:

1. **In the setup,** when the user continues from "Where did you hear about us", with
   an answer or without one. The next screen is already there, so nothing waits for the
   prompt. The app doesn't use the answer to the question to decide anything here.
2. **When the setup closes,** for a user who skipped that question, or when iOS couldn't
   show the prompt before. It waits until nothing is on screen (the starter questions, a
   required Premium screen) and one second has passed without a touch.
3. **At a quiet moment later:** nothing on screen, no lock running, no touch for four
   seconds, and not within ten minutes of a paywall, the setup or a rating question.

It never comes over a paywall, the Screen Time or the notification prompt, or a rating
question, nor while a required Premium screen is due. Nothing in the app depends on the
answer. The user can change it in iOS Settings → Privacy & Security → Tracking.

Until build 49 of 1.3.0 the prompt waited for the first unlocked day. Ali moved it into
the setup on 2027-01-01, because more people get that far.

## While it is off

App Store Connect refuses a build for review when its Info.plist has
`NSUserTrackingUsageDescription` and App Privacy says that nothing is used for
tracking. So a build made without the key also runs
`scripts/remove-tracking-text.mjs`, which takes that text out of the Info.plist and
its four translations. Builds 46 to 48 of 1.3.0 still had it.

## Turning it on

1. Merge the matching privacy policy in `celikj/tasklock-legal`.
2. Add the repository secret `TENJIN_SDK_KEY` (Tenjin → the app → SDK key).
   The TestFlight workflow then runs `scripts/enable-ad-measurement.mjs`, which writes
   the key and makes the app's privacy manifest declare tracking.
3. In App Store Connect → App Privacy, change these three types and leave the rest:

   | Type | Add the purpose | Used for tracking |
   | --- | --- | --- |
   | Identifiers → Device ID | Developer's Advertising or Marketing | Yes |
   | Usage Data → Product Interaction | Developer's Advertising or Marketing | Yes |
   | Purchases → Purchase History | Developer's Advertising or Marketing | Yes |

4. In Tenjin, connect Meta, TikTok and ChatGPT Ads to the app and map the events the same
   way on both paths: `setup_finished` (1) to Complete tutorial, `trial_started` (2) to
   Start trial, `purchase` (3) to Purchase (Tenjin's IAP postback). 0 is the install alone.
   Turn on one postback for purchases per network, not IAP and the custom event together. Tenjin takes the values as
   a table and gives a link that Meta's Events Manager imports; TikTok takes the
   table itself. Send one test install from a TestFlight build and look for it in Tenjin.
5. In App Review's notes, say where the prompt appears: "The tracking prompt appears in
   the setup, after the question 'Where did you hear about Steadlock?'. If that question is
   skipped, it appears when the setup closes."

Keep off, or installs and purchases are counted twice: RevenueCat's Tenjin, Meta
Ads and similar integrations, and any other SDK that sets conversion values.
RevenueCat's Apple Ads attribution (AdServices) is separate and stays on.

## Limits to know

- An ad install counts for the platforms' optimisation only in volume. Apple
  withholds conversion values from small campaigns, and Tenjin's guide says TikTok
  verifies an app after 3 to 5 attributed installs on three days in a row.
- A trial that becomes paid while the app stays closed is counted at the next open.
