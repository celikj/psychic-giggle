# The paywall test (from 1.3)

From 1.3 a new install either has the free plan or starts with the trial. This page says
who gets what, how to run the comparison in RevenueCat, and how to switch it off.

## Who gets what

| Group | Who | What they have |
| --- | --- | --- |
| `existing` | the app was on the device, or bought or downloaded by this Apple Account, before 1.3 | the free plan, always, also after a reinstall |
| `free` | a new user the test put in the control group | the free plan |
| `hard` | a new user the test put in the treatment group | the first run, then the free trial, a subscription or a lifetime purchase |
| `unassigned` | nobody could decide within a day of the first run, or the wall was switched off when they arrived | the free plan; left out of the comparison |

The group is decided once, kept on the device and never changed by a later offering, by
being offline or by the experiment ending. When the app can't tell whether someone is
new, they count as an earlier user.

The original version comes from Apple's `AppTransaction`. A build below
`AccessRules.firstBuild` is an earlier user. That number has to be the first build of 1.3
that goes to the App Store or lower, and above every build that was live before.

## The switch

One key in the **metadata of a RevenueCat offering**: `paywall`.

| Value | Where | Effect |
| --- | --- | --- |
| no key, `"free"`, or anything unreadable | the current offering | new users get the free plan |
| `"hard"` | the current offering, as the user's app receives it | new users start with the trial |
| `"off"` | any offering, `default` is the simplest | everyone has the free plan at once, whoever they are, without an app update |

**To switch it off:** RevenueCat › Product catalog › Offerings › `default` › Edit ›
Metadata, and save `{"paywall": "off"}`. The app reads it the next time it is opened
with a connection. Removing the key brings the groups back as they were.

Versions before 1.3 don't read the key.

## Running the test 50/50

Until these steps are done nobody meets the wall, because `default` has no `paywall` key.

1. Offerings › `default` › Duplicate. Name the copy `default_trial_first`. It must hold the
   same packages.
2. In the copy's metadata, save `{"paywall": "hard"}`. Leave `default` as it is, and leave
   it the current offering.
3. Experiments › New. Control: `default`. Treatment: `default_trial_first`.
4. Who takes part: new customers, app version 1.3.0 and later, 100%. RevenueCat splits them
   evenly.
5. Start it once 1.3 is live in the App Store. Sandbox and TestFlight purchases aren't
   counted in its results.

Don't edit the packages, prices or metadata of either offering while it runs.
Stopping an experiment in RevenueCat is final: everyone new then gets `default`. People
already in a group stay in it. To give all new users the trial-first start afterwards, put
`{"paywall": "hard"}` on `default`; to end it for everyone, use `"off"`.

## Reading the result

Compare `paywall_group = free` with `hard`, for `distribution = appstore`, installs since
the start of the experiment, by install and not by event:

- trial started, purchase completed and revenue for each new install;
- installs that never come back after the day they arrived, which is what an uninstall
  looks like in the data;
- how many are `unassigned`. If that is more than a few in a hundred, look for the reason
  before trusting the rest.

Decide on revenue per new install, not on trial starts. A wall always raises trial starts.

## What the wall does

- It comes after the first run, or when Premium has ended, only once RevenueCat has
  confirmed that there is no Premium and the plans have loaded.
- It has no close button. It offers the trial, the other plans, Restore, and "My tasks and
  data": the user's items to read, a backup to export, and the way to manage the
  subscription.
- "Continue for now" appears when the plans don't load, the App Store reports an error or a
  purchase waits for approval. It gives a day of the free plan.
- While it is up, no app is blocked, the uninstall lock is off, Strict Mode holds nothing,
  and reminders pause. Everything comes back with Premium.
- When a cancelled trial or subscription ends with the app closed, the Screen Time
  extension opens the locks at that moment.

## Trying it in TestFlight

TestFlight can't tell the original version, so a fresh install there gets the group of the
offering, which is `free` until the test runs. To choose one: open Profile, scroll to
the bottom, hold the version line under the About row for two seconds, and pick a group. The
line isn't on the About page itself. The same line is at the bottom of "My tasks and data". The menu exists only in TestFlight and sandbox builds. A group picked there is
decided again once the App Store version runs.
