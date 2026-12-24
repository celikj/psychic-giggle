# App Store screenshots

The source of the store screenshots for 1.2: seven shots, five languages
(`en-US`, `tr`, `de-DE`, `es-ES`, `fr-FR`), iPhone, iPhone Duo and iPad.

The look (Ali, 2026-12-24): high contrast, since pale, white screenshots get
lost in search results. Each shot has a two-line headline, one large symbol and
one piece of the app on a dark screen, on one sky and one ribbon that run
through all seven panels. Full app screens were tried and read as crowded.

| # | Headline (en) | On the screen |
| --- | --- | --- |
| 1 | Apps stay locked until it's done | Padlock, the locking list with one item open |
| 2 | The apps you scroll stay shut | A blurred Instagram icon, locked by Steadlock |
| 3 | Your to-do list is the key | A finished daily with its week |
| 4 | Finish your list, get your apps back | Open padlock, the same list finished |
| 5 | Lock your phone at bedtime | Moon, the bedtime card |
| 6 | Build streaks that stick | 10 days in a row |
| 7 | See how often you held back | 77, the week's chart |

Shots 1 and 2 also carry a line of trust under the device. Shots 2 and 6 have
no card, so the calm ones sit either side of the middle.

**Drawn or real.** The week strip, the bedtime card and the chart are cut from
the app's own screens. The symbols, the task rows and the shield in shot 2 are
drawn here: larger than in the app so they read at search size, and a simulator
cannot draw the shield.

**Other companies.** No prices, ratings, awards or user counts, and no other
company's name or icon, with one exception Ali chose: the blurred Instagram icon
and name in shot 2. If Apple or Meta objects, replace that symbol and line only.
Do not add TikTok: its rules ask for written permission first.

## Files

- `copy.js`: the store copy, per language.
- `set.js`, `set.css`: the seven panels, for iPhone, iPhone Duo and iPad.
- `make-pages.cjs`: writes `pages/<lang>-<phone|duo|ipad>.html`.
- `pick-raw.cjs`: fills `raw/<locale>/` with the app's screens.
- `pieces.py`: cuts `pieces/<locale>/` from them.

`raw/`, `pieces/` and `pages/` are not kept in the repo.

## Rebuild

```bash
# The app's screens, after the app's look or texts change:
gh workflow run screenshots.yml -f set=raw
gh run download <run id> -D /tmp/raw
cd docs/app-store/screenshots
node pick-raw.cjs /tmp/raw     # fills raw/ from the iOS 18 and 26 drawings
python pieces.py              # needs Pillow and numpy; look at the cuts after the app's look changes
node make-pages.cjs
# export (Playwright; export.js comes with the aso-shots skill):
node export.js pages/en-phone.html out/en/iphone-6.9 ios-6.9 --no-gl   # 1320 x 2868
node export.js pages/en-phone.html out/en/iphone-6.3 ios-6.3 --no-gl   # 1206 x 2622, required
node export.js pages/en-duo.html   out/en/iphone-duo 2007x2853 --no-gl # iPhone Duo
node export.js pages/en-ipad.html  out/en/ipad-13    ipad-13 --no-gl   # 2064 x 2752
```

The PNGs are not kept in the repo; App Store Connect holds the uploaded set.
