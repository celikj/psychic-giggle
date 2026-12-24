# App Store screenshots

The source of the store screenshots for 1.2: seven shots, five languages
(`en-US`, `tr`, `de-DE`, `es-ES`, `fr-FR`), iPhone, iPhone Duo and iPad.

The screens are the app's own, drawn by the app's code on a simulator with
sample items, never redrawn by hand (Ali, 2026-12-24). The look is high
contrast, since pale, white screenshots get lost in search results: the app's
dark screens sit on orange, its light ones on near-black, with large headlines
and a large phone.

| # | Kicker | Headline (en) | Screen |
| --- | --- | --- | --- |
| 1 | STEADLOCK | Lock apps until it's done | Blocks, locked (dark) |
| 2 | LOCKING TASKS | Pick a task, pick your distractions | Today, the dailies (light) |
| 3 | UNLOCK | Check it off, get your apps back | Blocks, unlocked (dark) |
| 4 | BLOCK STATS | See how often you held back | Block statistics (light) |
| 5 | SLEEP LOCK | Lock your phone at bedtime | Sleep, setting the times (dark) |
| 6 | STREAKS | Build streaks that stick | Stats (light) |
| 7 | PRIVACY | Your Screen Time stays private | About: your data stays yours (dark) |

A simulator cannot draw the to-dos list, the screen time report or the shield
over a locked app, so no shot shows them. The status bar, the Dynamic Island
and the phone's tab bar are drawn around the screens: the bar's iOS 26 glass
comes out blank offscreen, so it is a solid capsule of the same measures. No
other company's name or icon, no prices, ratings or user counts.

## Files

- `copy.js`: the store copy, per language.
- `set.js`: the seven panels, and which of the app's screens each one shows.
- `make-pages.cjs`: writes `pages/<lang>-<phone|duo|ipad>.html`.
- `raw/<locale>/<light|dark>-<phone|duo|ipad>-<name>.png`: the app's screens
  (not kept in the repo).

## Rebuild

```bash
# The app's screens, after the app's look or texts change:
gh workflow run screenshots.yml -f set=raw
gh run download <run id> -D /tmp/raw
cd docs/app-store/screenshots
node pick-raw.cjs /tmp/raw     # fills raw/ from the iOS 18 and 26 drawings
node make-pages.cjs
# export (Playwright; export.js comes with the aso-shots skill):
node export.js pages/en-phone.html out/en/iphone-6.9 ios-6.9 --no-gl   # 1320 x 2868
node export.js pages/en-phone.html out/en/iphone-6.3 ios-6.3 --no-gl   # 1206 x 2622, required
node export.js pages/en-duo.html   out/en/iphone-duo 2007x2853 --no-gl # iPhone Duo
node export.js pages/en-ipad.html  out/en/ipad-13    ipad-13 --no-gl   # 2064 x 2752
```

The PNGs are not kept in the repo; App Store Connect holds the uploaded set.
