---
version: 1
slug: "urces-tasklockkit-onboardingscreens-swift-34a9ca13"
primary_target: "ios/App/TaskLockKit/Sources/TaskLockKit/OnboardingScreens.swift"
related_targets: ["ios/App/TaskLockKit/Sources/TaskLockKit/OnboardingFlow.swift","ios/App/TaskLockKit/Sources/TaskLockKit/Palette.swift","ios/App/App/NativeOnboarding.swift"]
---

# The first run (onboarding)

## Scope

TaskLockKit: `OnboardingFlow.swift` (rules), `OnboardingModel.swift`, `OnboardingScreens.swift`, the house tokens in `Palette.swift`. Glue: `ios/App/App/NativeOnboarding.swift` (the presenter and the app-only effects). Twelve screens in Opal 3.145's order (PR #160, P3-22). Out of scope: the paywall itself (PR #161), the routine builder, the shell.

## Mode

Operate, with a Persuade opening: the person sets up blocking and must leave with one real lock.

## Audience and job

Anyone losing time to their iPhone; there is no persona (PRODUCT.md). They arrive just after installing the app. Their job: allow Screen Time, pick the apps, save a first locking task, and see it working.

## What the surface must prove

One promise: task, lock, unlocked when done. Proof: a looping demo of a task checked off and the apps opening, then the person's own first lock, tried for real.

## Constraints

- Ali's rule (2026-12-20): the buttons' placement and style and the lengths of the texts resemble the reference's, never identical. Never its name, wording, images, prices or features.
- Nothing about gems, focus scores, streak flames, or timers for their own sake.
- Every telemetry event name stays. No answer leaves the device except `acquisition_channel`.
- Dark in both appearances (Ali's pick). Built on `Palette`'s tokens. Reduce Motion turns every animation into a plain state change; every control has its VoiceOver label; texts hold at the largest type size in five languages.

## Direction contract

### THESIS

The first run is the dark of a cinema just before the lights come up, laid out the way the category expects. It refuses the category's fear opening (hours lost, years gone) and sells one thing: a lock that opens when the task is done.

### OWN-WORLD

A warm near-black house with one soft beam falling from the top edge. A warm off-white is the screen: text, and the one pill button of each screen. Brand amber-orange is the light: in the padlock's keyhole, in the check of a chosen row, in the thin progress line. Done-green appears only for "open". The padlock is the centrepiece and the face; it is orange with a glow, as the app icon and the launch screen show it. System type throughout, rounded bold for figures.

### STORY

The person arrives at a shut padlock in the beam and reads one promise typed out, then starts. Each answer lets a little more light into the keyhole. A figure shows the time they could win back this year. They allow Screen Time, meet Premium, watch a task get checked off and the room flood with light, set their own first lock, try it and find it shut, say whether they like it, turn on reminders, add the widget, and leave knowing exactly how the lock opens.

### FIRST VIEWPORT

390 by 844 points. Top right, "Skip" in warm white at 60 percent. Centre, 250 to 400 from the top: the orange padlock, 150 points tall, shut, its glow soft, in a beam that widens from the top edge. Under it the tagline types itself out in two centred lines, title 2 semibold: "Finish first. Scroll later." Then one grey line: the app's name keeps distracting apps locked until the planned things are done. At the bottom: the restore line as plain text at about 690, and a pill button 54 points tall, 16 from each side, warm off-white with near-black text: "Get started".

### FORM

seed:053d9b67230feef9. The assigned direction is candidate 5 of the grounded list (the dark of a cinema before the feature); the structure is pinned by Ali's brief (the reference's screens in their order). Ali's steer on 2026-12-20: "I want a mixture of first and the last option", the assigned direction and the category standard. So the standard's skeleton wears the cinema's atmosphere.

### FINISH

"unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance"

## Open decisions

- The age band is not asked (three questions on that screen, as the brief lists them).
- The goal question is a list of rows, as the real reference shows, not chips.
- "Where did you hear about us?" is its own screen before Screen Time.
- The rating ask is a yes-or-no question, as the reference has it, so it sends one new event instead of a star count.
