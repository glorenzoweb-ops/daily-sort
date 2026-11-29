# Screenshots of every screen

Takes a picture of every main screen (Home, the daily, the result after a
solve, Unwind, Settings, Extras, Daily Sort+, Stats, How to, My puzzles,
the streak and Friends) on an iPhone SE and a Pro Max, in light, dark and
true black: 72 pictures. Use it before a release to catch cut-off text and
overlaps.

```sh
flutter build web --release --no-web-resources-cdn --dart-define=FAKE_STORE=true -o build/screens-web
node tool/screenshots/shoot.mjs        # pictures in build/screenshots/
```

- Needs Node and Playwright (`npm i -g playwright && npx playwright install chromium`).
- `ONLY=home,plus` takes only some screens, `SCALE=2` takes sharp ones.
- The result screen solves today's daily through the screen reader labels
  (`solver.mjs`), so it also checks that every tube is labeled.
