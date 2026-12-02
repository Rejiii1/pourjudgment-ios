# Pour Judgment (iOS)

Bourbon tastings with friends. Everyone scores each pour on their own iPhone, scores stay hidden
until the whole table has scored, then everyone ranks the flight, votes, and the winner is revealed
from last place to first on every phone. Native SwiftUI, with **no server**: data lives on the phone
(Core Data) and syncs through iCloud; a tasting is shared with CloudKit sharing (an invite link in
the group chat).

## Features

- **Tastings**: name, date, place and an intro; blind or not; score out of 5 or 10.
- **Lineup** from the built-in library (146 bourbons, ryes and Tennessee whiskeys with nose,
  palate and finish notes), 10 ready-made flights, or your own bottles. Reorder and edit pours.
- **Scoring**: big score buttons, flavor tags, nose / palate / finish / comment, added water.
  Library notes stay tucked away until you've scored, so they don't steer you.
- **Hidden scores**: a pour reveals once everyone at the table has scored it (host can reveal,
  hide or mark someone away). Your score locks once revealed.
- **Blind mode**: pours show as Pour A, B, C. Guess the bottle and proof for points. Host can peek.
- **Rank and vote**: drag-free up/down ranking seeded from your scores; votes for *I'd buy a
  bottle*, *Biggest surprise* and *Crowd pleaser*.
- **The reveal**: last place to first with a card flip, then awards (toughest grader, softest touch,
  contrarian, hive mind, needs a splash, poet laureate, golden palate).
- **Results**: Borda standings with averages, votes, awards, guessing game, biggest fight, every
  score and note per pour, share as text or an image card.
- **Pass the phone**: guests without the app score on the host's phone.
- **Library**: search and filter, shelf and wish list, private notes, your history with a bottle,
  custom bottles with photos.
- **Journal**: everything you've scored, your top pours and the flavors you find most.
- **Pricing**: free up to 4 tasters; one-time unlock for up to 12; one-time pass per event over 12.
  Only the host pays (StoreKit 2).

## Layout

```
PourJudgment/
  App/        entry point, tabs, invite acceptance
  Model/      Core Data entities, model built in code (CloudKit-compatible)
  Logic/      pure, tested: Results (reveal, ballots, standings, votes, awards, guessing), Library, Format
  Store/      Persistence (private + shared iCloud stores), TastingStore (all writes), Identity,
              Purchases (StoreKit 2), Demo data, SyncLog, ImageTools
  Views/      SwiftUI
  Resources/  Library.json and Flights.json (generated), assets, privacy manifest
PourJudgmentTests/  XCTest, placeholder data only
tools/        library sources (library_*.txt) and generators for Library.json, the icon and the CloudKit schema
schema/       cloudkit.ckdb (imported with cktool)
docs/         GitHub Pages site (privacy, support), release and App Store notes
```

## Build

There is no local Mac requirement: GitHub Actions is the compiler.

- `project.yml` is the source of truth ([XcodeGen](https://github.com/yonaskolb/XcodeGen)). The
  `.xcodeproj`, `Info.plist` and entitlements are generated and gitignored.
- CI runs the personal-data scan, then builds and tests on a simulator for every PR and push to `main`.
- On a Mac: `brew install xcodegen && xcodegen generate && open PourJudgment.xcodeproj`.
- Library: edit `tools/library_*.txt` (one bottle per line) and run `python3 tools/build_library.py`.
- Model change: edit `Model/Models.swift`, run `python3 tools/make_schema.py`, then import and deploy
  the schema (docs/RELEASING.md).

The public repo uses the placeholder bundle ID prefix `com.example`. The release workflow writes the
real one from the `BUNDLE_ID_PREFIX` repository variable.

## Privacy rules for this repo

No personal data, ever: no emails, hostnames, IP addresses, paths from personal machines or servers,
secrets, or real exports. Tests and demo data use placeholder names.

```bash
scripts/install-hooks.sh          # pre-push hook that runs the scan
scripts/scan-personal-data.sh     # run it by hand
```

## Releasing

See [docs/RELEASING.md](docs/RELEASING.md) and [docs/APP_STORE.md](docs/APP_STORE.md).
