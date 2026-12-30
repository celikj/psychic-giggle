# App Store screenshots

The source of the store screenshots for 1.3: seven shots, five languages
(`en-US`, `tr`, `de-DE`, `es-ES`, `fr-FR`), iPhone, iPhone Duo and iPad.

The look (chosen by Ali from drawings, 2026-12-29): a flat color per shot, and
Peek large on top of the phone in shots 1, 4 and 5, where the lock changes.
The full phones between them keep it from repeating itself. The two-line
headlines and their order are the ones 1.2 had.

| # | Headline (en) | On the screen |
| --- | --- | --- |
| 1 | Apps stay locked until it's done | Peek in the keyhole, the locking list with one item open |
| 2 | The apps you scroll stay shut | A blurred Instagram icon, locked by Steadlock |
| 3 | Your to-do list is the key | Three finished dailies with their streaks |
| 4 | Finish your list, get your apps back | Peek jumps out, the same list finished |
| 5 | Lock your phone at bedtime | Peek asleep, the bedtime card |
| 6 | Build streaks that stick | 10 days in a row |
| 7 | See how often you held back | 77, the week's chart |

Shot 2 also carries a line of trust under the device.

**Drawn, after the app.** Everything is drawn here, larger than in the app so it
reads at search size. Peek is the app's own figure (`PeekArt.swift`: almost,
open, asleep). The bedtime card follows the sleep lock on Blocks
(`EngagementScreens.swift`), the chart follows `StatsBars`, and their labels are
the app's own strings. When one of these changes in the app, change it here: 1.2's
shot 3 showed a week of checks under a daily, which 1.3 no longer has.

**Colors.** Peek's lock is cherry and Peek is yellow, so a shot with Peek on it
never has a cherry or yellow ground.

**Other companies.** No prices, ratings, awards or user counts, and no other
company's name or icon, with one exception Ali chose: the blurred Instagram icon
and name in shot 2, which App Review accepted with 1.2.0. If Apple or Meta
objects, replace that symbol and line only. Do not add TikTok: its rules ask for
written permission first.

## Files

- `copy.js`: the store copy and the app's labels, per language.
- `peek.js`: Peek's three moods as SVG.
- `set.js`, `set.css`: the seven panels, for iPhone, iPhone Duo and iPad.
- `make-pages.cjs`: writes `pages/<lang>-<phone|duo|ipad>.html`.
- `render.cjs`: draws the pages as store-ready files, `out/<locale>/<size>/`.

`pages/` and `out/` are not kept in the repo.

## Rebuild

```bash
cd docs/app-store/screenshots
node make-pages.cjs
node render.cjs                # needs Playwright with Chromium, and the web for its fonts
```

## Upload

Ali runs the "App Store screenshots" workflow from Actions, with the version:

- `preview` draws the set (artifact `store-set`) and lists what would change.
- `upload` replaces the screenshots of a version that is not in review.
- `upload-and-submit` takes a waiting version back from review, replaces the
  screenshots and submits the same items again. The version goes to the end of
  Apple's queue.

`scripts/store-screenshots.mjs` does the work, through the asset library of the
App Store Connect API. Uploading also removes the product page header and the
Search Results asset. Custom product pages keep their own images. A run that
stops halfway can be started again.
