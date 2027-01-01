# Risk of Rain 2 damage calculator

Live at **https://riskofrain2calculator.netlify.app**

Pick a survivor, a skill, your items and a target, and see the real DPS: proc chains, crits, luck, attack speed, cooldowns, armor and damage over time included.

- All 21 survivors and their damaging skills, including the DLC ones and Heresy items
- 78 items that affect damage, plus damage equipment, with void items corrupting their counterparts
- A breakdown of where the damage comes from
- Best next item: what one more of each item would add to this exact build
- Stacking curves, build comparison, undo, saved builds and share links
- Links and saved builds from the old version still open

## Run it

There is no build step and there are no dependencies. Serve the folder with anything:

```bash
python3 -m http.server 8123
```

Run the tests (Node 20 or newer):

```bash
npm test
```

## How it works

| File | What it does |
| --- | --- |
| `js/data/catalog.js` | Survivor, item and enemy stats from the wiki |
| `js/data/skills.js` | What each skill hits for, how often, and its proc coefficient |
| `js/data/effects.js` | Item descriptions and the situational effects you can switch off |
| `js/engine.js` | The damage maths. No DOM, fully tested |
| `js/state.js` | Share links, saved builds, and importing from the old site |
| `js/ui.js`, `js/worker.js` | The page, and the item ranking that runs in the background |

The engine works with averages instead of random rolls. Each hit rolls every on-hit item with `chance x proc coefficient`, then luck. Whatever procs can proc the remaining items, and an item never appears twice in one chain. The target then applies Crowbar, crits, armor and so on. A fight is averaged over the whole health bar, so Crowbar and execute damage count for the right share of it.

**Adding an item:** add its description to `effects.js`, its maths to `engine.js` (`computeStats` for stats, `propagate` for on-hit effects), and a test with a number worked out by hand.

Every hit is assumed to connect and falloff is ignored. The page itself lists what is not modelled.

## iPhone and iPad app

`ios/RoR2Calculator.xcodeproj` is a native app (iOS 26.1 or newer) that runs the same engine as the website, so both always give the same numbers. After changing anything in `js/`, update the app's copy:

```bash
npm run bundle
```

`npm test` fails if you forget. The Tools tab (auto-build, starter builds, 3D printer helper, rankings, the draft game and so on) and the tips on the Results tab get their answers from `tools/lab.js`, which the website doesn't use, so run it after changing that too. To run the app on your own phone, open the project in Xcode and choose your team under Signing & Capabilities.

On iPad and an open iPhone Duo held sideways, the results sit beside the build. On the Duo the two columns meet at the fold. `ios/RoR2Calculator/Model/Panes.swift` decides the sizes.

The app uses the same `icons` folder as the website, so it contains the game's artwork. To build it without, remove `icons` from the project in Xcode: items then fall back to the SF Symbols in `ios/RoR2Calculator/Model/Glyphs.swift`.

The app icon comes in 16 colours, chosen under Settings. `tools/app-icons.py` draws them all from one design. To add one, add its colours there, run the script, then add the same name to `AppIcon` in `ios/RoR2Calculator/Views/SettingsView.swift`.

## Credits

Data and icons come from the [Risk of Rain 2 Wiki](https://riskofrain2.wiki.gg). Risk of Rain 2 and its artwork belong to Hopoo Games and Gearbox. This is an unofficial fan project.
