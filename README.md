# GolfBet

An iPhone app for tracking golf gambling games with your regular group —
Skins, Nassau, Wolf, Banker, Vegas/Daytona, and Bingo Bango Bongo — with
live score entry that syncs across everyone's phone and a settlement
screen that tells you exactly who owes whom at the end of the round.

## How it's built

- **Native SwiftUI**, targeting iOS 17+.
- **Firebase** (Authentication + Firestore) for accounts and live sync — no
  server to run or maintain yourself.
- **`GolfBetCore`** — a standalone Swift package with zero UI/Firebase
  dependencies that contains every scoring rule as a pure, testable
  function. It's used both by the app and directly by `swift test`.

```
GolfBet/
├── GolfBetCore/          Swift package: models + scoring engines + tests
│   ├── Sources/GolfBetCore/
│   │   ├── Models/        Player, Course, RoundContext, GameInstance...
│   │   ├── Engines/        SkinsEngine, NassauEngine, WolfEngine,
│   │   │                   BankerEngine, VegasEngine, BingoBangoBongoEngine
│   │   └── Settlement/     SettlementCalculator (nets + minimizes payments)
│   └── Tests/GolfBetCoreTests/
├── GolfBetApp/            SwiftUI app target
│   ├── App/                App entry point, Firebase bootstrap
│   ├── Models/             Firestore document models
│   ├── Services/           AuthService, GroupService, RoundService,
│   │                        GolfCourseAPIService (real course import)
│   ├── Views/               Auth, Groups, Rounds (setup/scorecard/
│   │                        leaderboard/settlement), Profile
│   └── Resources/           Assets.xcassets, Info.plist,
│                            GoogleService-Info.plist + Secrets.xcconfig (you add these)
├── project.yml             XcodeGen project definition
└── firestore.rules
```

## ⚠️ About this build

This project was authored in a Linux container with no Xcode and no
network access to `download.swift.org` (both blocked by the environment's
network policy), so **the SwiftUI/Firebase app code has not been compiled
here**. `GolfBetCore` — the actual game-scoring logic — has full unit test
coverage (see `GolfBetCore/Tests`) that you should run first:

```bash
cd GolfBetCore
swift test
```

That exercises every game engine and the settlement calculator against
hand-computed expected results. The app layer (SwiftUI views, Firebase
services) is written carefully and follows standard patterns, but treat it
as **unbuilt** until you open it in Xcode — there will likely be a few
small fixes needed (import paths, minor API drift against whatever
Firebase SDK version Xcode resolves, etc.).

## Setup

### 1. Install XcodeGen

The Xcode project itself isn't committed (generated project files are
noisy to diff and merge); it's generated from `project.yml`.

```bash
brew install xcodegen
```

### 2. Create a Firebase project

1. Go to the [Firebase console](https://console.firebase.google.com) and
   create a new project.
2. Add an iOS app with bundle ID `com.golfbet.app` (or change
   `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml` to match whatever you use).
3. Download the generated `GoogleService-Info.plist` and place it at
   `GolfBetApp/Resources/GoogleService-Info.plist`. This file is
   git-ignored on purpose — it's per-environment and shouldn't be committed.
4. In the Firebase console, enable **Authentication → Sign-in method →
   Email/Password**.
5. Enable **Firestore Database** (start in production mode — the security
   rules in `firestore.rules` lock it down).

### 3. Deploy the Firestore security rules

```bash
npm install -g firebase-tools
firebase login
firebase init firestore   # point it at the project you just created, keep the existing firestore.rules
firebase deploy --only firestore:rules
```

The rules restrict every group and round to its member UIDs, and restrict
user profile writes to the signed-in user's own document.

### 4. Add a golfcourseapi.com key (optional, for real course import)

Round setup can pull a real course's name, holes, par, and stroke index
from [golfcourseapi.com](https://www.golfcourseapi.com) instead of you
typing a scorecard in by hand. The key is never hardcoded — it's injected
at build time from a git-ignored xcconfig file:

```bash
cp GolfBetApp/Resources/Secrets.xcconfig.example GolfBetApp/Resources/Secrets.xcconfig
# then edit Secrets.xcconfig and set GOLF_COURSE_API_KEY to your real key
```

`xcodegen generate` will fail if `Secrets.xcconfig` doesn't exist at all —
if you don't want this feature, copy the example as-is and leave the
placeholder value; "Import Real Course" will just show an error instead of
results. This repo's dev environment couldn't reach the live API to verify
the exact response shape, so `GolfCourseAPIModels.swift` decodes a hole's
stroke index somewhat defensively (tries `handicap`, `hcp`, `index`, and
`stroke_index`); if a real response doesn't decode, that's the first place
to check.

### 5. Generate and open the Xcode project

```bash
xcodegen generate
open GolfBet.xcodeproj
```

In Xcode, select the `GolfBet` target → Signing & Capabilities → pick your
own Development Team (the placeholder in `project.yml` is empty). Then
build and run on a simulator or device.

## Games and how money is calculated

Every game is a pure function of the scorecard (`RoundContext` → dollar
payouts per player), so results update live as strokes are entered and the
same functions produce the final settlement. Money conventions used
throughout:

- **Skins** — lowest score on a hole wins the pot; ties carry the pot to
  the next hole (configurable). Everyone antes `$ per skin` each hole.
- **Nassau** — separate bets on front 9 / back 9 / total 18, match play or
  stroke play, 1v1 or 2v2 (best ball). Supports manual presses (a new bet
  starting from any hole to the end of that 9).
- **Wolf** — the wolf role rotates every hole through a fixed 4-player
  order; the wolf picks a partner (2v2, best ball) or goes lone wolf
  (1 vs. best ball of the other 3, for a configurable multiplier). Money
  moves pairwise between every winner and loser on the hole.
- **Banker** — hole 1's banker is picked by hand (a dropdown right on that
  hole's scorecard card); every hole after that, the bank passes to
  whoever had the single outright lowest score on the *previous* hole. A
  tie is resolved two ways: if the outgoing banker was one of the tied
  players, they keep the role outright; otherwise (a group of non-bankers
  tied and beat the banker), it goes to whichever of them had the better
  score on the hole before that — e.g. Dave banks hole 3 and loses it to
  Joe and Sam tying at 4; Joe shot a 4 on hole 2 and Sam a 5, so Joe banks
  hole 4. The banker plays a separate 1-on-1 match against
  each other player that hole, so they can win against one opponent and
  lose to another on the same hole. Pricing
  is per hole, not fixed for the round: each golfer sets their own price
  for their match that hole (never below the round's agreed minimum bet),
  and the banker can propose a max for the hole. Either side of a match
  can press to double it; if both press it quadruples — the banker's own
  press always applies on top of their own cap (they can choose to press
  past a number they set). A round-level toggle auto-doubles a match when
  either player makes birdie or better. When net scoring is on, strokes
  are allocated match-play style: only the *difference* between the
  banker's and that specific opponent's handicap matters for their
  head-to-head match (e.g. a 19 playing a 15 gets a stroke on the 4
  hardest holes by real stroke index), not either player's absolute
  handicap — the scorecard shows a small indicator on whichever player
  gets the stroke on the current hole.
- **Vegas/Daytona** — two 2-player teams; each team's two scores combine
  into a two-digit number (better score first), lower number wins the
  difference in points. Includes an optional, off-by-default "flip" house
  rule that inflates a team's number when they blow up a hole — this
  varies a lot by group, so it's clearly flagged in code and defaults off.
- **Bingo Bango Bongo** — points for first on the green, closest to the
  pin once everyone's on, and first in the hole. Unlike the other games
  this isn't derived from strokes; whoever is scoring taps in the winner
  of each category per hole.

All games' payouts for a round are netted together and reduced to the
smallest set of "X pays Y $Z" transactions by `SettlementCalculator`.

## Data model (Firestore)

```
users/{uid}                          — profile (display name, email)
groups/{groupID}                     — friend group: members (uids) + guest players
groups/{groupID}/rounds/{roundID}    — one round: course, players, games, live strokes
```

Strokes are stored as a flat map (`playerID_hHole` → score) rather than an
array so a single stroke entry writes as a targeted field update instead
of a whole-document read-modify-write — important since every player's
phone may be writing to the same round simultaneously.

Each configured game's live, in-round decisions (Wolf partner picks,
Banker doubles, Bingo Bango Bongo awards, Nassau presses) live inside that
game's own config on the `games` array, so they sync the same way as
everything else.
