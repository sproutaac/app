<p align="center">
  <img src="https://raw.githubusercontent.com/sproutaac/.github/main/brand/sprout-mark.png" width="88" alt="Sprout AAC logo">
</p>

# Sprout AAC

**A free, open-source Augmentative and Alternative Communication (AAC) app for children with autism, cerebral palsy, and developmental delays.**

<p>
  <!-- Badges are committed SVGs so they load even when shields.io doesn't. release.svg is regenerated on each version bump; test/release_badge_test.dart checks it -->
  <img src="docs/badges/app-store-v1.svg" alt="App Store: planned for v1.0"/>
  <img src="docs/badges/google-play-v1.svg" alt="Google Play: planned for v1.0"/>
  <a href="https://github.com/sproutaac/app/releases/latest"><img src="docs/badges/release.svg" alt="Latest release"/></a>
  <a href="LICENSE"><img src="docs/badges/license-gpl-3.0.svg" alt="License: GPL v3"/></a>
  <a href="https://github.com/sproutaac/app/actions/workflows/ci.yml"><img src="https://github.com/sproutaac/app/actions/workflows/ci.yml/badge.svg" alt="CI status"/></a>
</p>

Sprout exists because no child should be without a voice due to cost. Every feature is free. Always.

> **Status: pre-release — not yet on the App Store or Google Play.** We're building in public. An unsigned [v0.2.0 macOS build](https://github.com/sproutaac/app/releases/tag/v0.2.0) is available for developers and SLPs comfortable testing unfinished software; iOS can be built from source. v0.3 (sharing boards in the Open Board Format) is in active development. iPad, iPhone and Android test builds and the App Store and Google Play launch come in v1.0 (see the [roadmap](#roadmap)). [Join the waitlist](https://sproutaac.org) to hear when the app-store release is ready.

---

## Why Sprout?

The leading AAC apps cost $249+. Research shows only **32% of minority families** have access to an AAC device versus 84% of white families. The last widely-used free alternative (Cboard) moved behind a paywall in 2024.

Sprout is permanently free, open-source, and built with the AAC community — not just for it.

---

## Core Principles

1. **Offline-first** — works with no internet. Data never waits on a network call.
2. **Motor planning stability** — cells never move. Once a child learns where "more" is, it stays there.
3. **Privacy-safe** — child data never leaves the device unless the family explicitly exports it.
4. **Accessibility within the accessibility app** — switch scanning, high contrast, OpenDyslexic font, adjustable grid sizes.
5. **Built with the community** — SLPs and families involved from day one.

---

## Features

### v0.1 — MVP (released, macOS)
- [x] Guided 5-step onboarding flow
- [x] Three starter boards: Little Communicator (3×3), Growing Voice (4×4), Big Talker (5×5)
- [x] Open Board Format (OBF) templates with Fitzgerald Key color coding
- [x] ARASAAC symbol search: 30,000+ free pictograms, no account needed. *Broken in the v0.1.0 macOS build; fixed in v0.1.1 ([#10](https://github.com/sproutaac/app/issues/10)).*
- [x] Communication screen with sentence bar and native offline TTS
- [x] On-device word prediction (bigram model, trains silently from every tap)
- [x] Multi-child profiles
- [x] Caregiver edit mode — PIN-gated board editor (add, edit, delete cells)

### v0.2 — released Dec 29, 2026
- [x] Local backup and restore ([#18](https://github.com/sproutaac/app/issues/18)): Edit Mode's menu saves everything (profiles, boards and cell positions, voice and access settings, photos, word-prediction data) to one `.sprout` file through the share sheet (a save dialog on the Mac). Restore previews the file, then replaces what's on the device or adds its profiles alongside; a new device can restore from the welcome screen. The file is versioned and also holds each board in Open Board Format. It never includes the caregiver PIN, and it only goes where the family sends it.
- [x] Tablet and phone layout ([#16](https://github.com/sproutaac/app/issues/16)): checked on 9 device sizes from a small Android phone to a 13-inch iPad. Phones stay upright so board buttons stay at least 60 pt (turned sideways, a 5×5 board shrank to 33 pt); tablets and the Mac turn freely. Onboarding scrolls on short screens and keeps a readable width on tablets, single-word labels shrink to fit instead of breaking mid-word, Edit Mode's cells fill their squares, and profile cards center on wide screens.
- [x] Profile photos ([#43](https://github.com/sproutaac/app/issues/43)): when children share a device, each can find their own board by their face. Take or choose a photo in setup or from Edit Mode's menu; it's copied into the app at a small size, stays on the device (and in backups), and falls back to the first letter if it's ever missing.
- [x] Edit Mode PIN boxes take digits only ([#42](https://github.com/sproutaac/app/issues/42)).
- [x] PIN kept as a salted hash ([#44](https://github.com/sproutaac/app/issues/44)): in the app's own storage on the Mac (the Keychain asked for the login password after every update, because builds are unsigned until v1.0) and in secure storage on iPad, iPhone and Android. A v0.1.x PIN moves over once, and one with letters still unlocks.
- [x] Move and swap buttons ([#45](https://github.com/sproutaac/app/issues/45)): in Edit Mode, drag a button onto another to swap them or onto an empty spot to move it (press and hold first on touch screens), or tap "Move or swap" in its editor and then tap the new spot. Every change can be undone. Buttons still never move unless a caregiver moves them.
- [x] Changing a button's picture, first in Edit Cell ([#47](https://github.com/sproutaac/app/issues/47)): the current picture at a glance with Change picture; a new symbol brings its word along unless one was typed, and replaces the button's own photo. Saving and every move show a short confirmation, with Undo for moves.
- [x] Add a word ([#48](https://github.com/sproutaac/app/issues/48)): tap an empty spot in Edit Mode, or Add a word in its bar, search, and pick a picture. The button is set up the way setup builds boards: a word from a starter board gets that board's color and spoken text, and any other word gets the Fitzgerald Key color for its ARASAAC word type (people yellow, actions green, describing words purple, things orange, social words pink), with whichever of white or dark text reads better. "Set it up by hand" opens the full form.
- [x] A PIN for each profile ([#52](https://github.com/sproutaac/app/issues/52)): setup ends with a "Choose a caregiver PIN" step; Edit Mode opens with that profile's PIN and its menu can change it; each profile card's menu deletes the profile after its PIN and a confirmation that offers a backup first. Profiles from before keep the device's earlier PIN until it's changed.
- [x] Restore from a backup when adding a profile on the home screen ([#50](https://github.com/sproutaac/app/issues/50)).
- [x] Adding a profile from the home screen goes through setup ([#53](https://github.com/sproutaac/app/issues/53)), so every new profile gets a starter board, favorites, a photo and its PIN, or can come from a backup.
- [x] Readable text on every button ([#51](https://github.com/sproutaac/app/issues/51)): each button's text is white or near-black, whichever has more contrast with its color, worked out when it's drawn, so existing boards and the starter boards (which stored white text, 2.5:1 on the green "want") read well too. Setup's template previews show the real colors.
- [x] Edit Cell saves the chosen color ([#49](https://github.com/sproutaac/app/issues/49)); since v0.1.0 it had saved near-black.
- [x] A warmer look ([#54](https://github.com/sproutaac/app/issues/54)): a green header on the home screen and a color for each child (their card, their letter, a line under their board's sentence bar), a cream background behind the board, a filled Speak button, and Edit Mode's title showing whose board it is.
- [x] Favorites from setup on the board ([#46](https://github.com/sproutaac/app/issues/46)): the favorites picked in setup used to be dropped. Edit Mode now shows them in a row above the board: drag one onto a spot or tap it and then a spot. Replacing a word asks first and keeps the button's spot and color.
- [x] Word prediction strip ([#19](https://github.com/sproutaac/app/issues/19)): a row of large suggested next words between the sentence bar and the board, from the on-device word-pair model. Tapping one says it the way its button would and adds it to the sentence. Off by default; caregivers turn it on per child in Edit Mode's menu. While on, it always keeps the same height, so board buttons never move. The model learns only from spoken words and suggestions (not backspace, clear or navigation), and clear starts a new sentence.

### v0.3 — in active development
- [x] Switch access and eye gaze in setup are marked as coming instead of half-working, and scanning skips hidden buttons and can't break on an empty board ([#55](https://github.com/sproutaac/app/issues/55))
- [ ] Open Board Format (OBF) import and export ([#7](https://github.com/sproutaac/app/issues/7))
- [ ] Board sharing by share code ([#8](https://github.com/sproutaac/app/issues/8))
- [ ] SLP → family board push ([#9](https://github.com/sproutaac/app/issues/9))

## Roadmap

Each version is a [milestone](https://github.com/sproutaac/app/milestones) with its issues. The same plan is on [sproutaac.org](https://sproutaac.org/#roadmap).

| Version | Focus | What's in it |
|---|---|---|
| [v0.1.1](https://github.com/sproutaac/app/milestone/1) | Fixes (released Dec 10, 2026) | Symbol search, Growing Voice colors, the macOS app name, real screenshots for the site, Open the board after setup, the macOS editor PIN, landscape boards, no doubled "I", prediction strip held for v0.2 |
| [v0.2.0](https://github.com/sproutaac/app/milestone/2) | Backup, predictions and easier editing (released Dec 29, 2026) | **Local backup and restore**, the word prediction strip, profile photos, a PIN for each profile, adding a word in two taps, moving and swapping buttons in Edit Mode, setup's favorites on the board, readable text on every button, a warmer look, a phone and tablet layout pass, macOS builds attached to each release automatically |
| [v0.3.0](https://github.com/sproutaac/app/milestone/3) | Sharing (in active development) | OBF import/export, board sharing by share code, SLP → family board push, switch-access fixes from setup |
| [v0.4.0](https://github.com/sproutaac/app/milestone/4) | Access | Switch scanning (single and dual), 42- and 84-cell grids, **Spanish** (interface, boards, voices, symbol search) |
| [v1.0.0](https://github.com/sproutaac/app/milestone/5) | App Store and Google Play | iPad and iPhone (TestFlight) and Android (Play testing) test builds, a beta with families and SLPs, accessibility and security/privacy audits, SLP-reviewed starter boards, store listings, launch |
| After v1.0 | Community | Eye gaze, optional end-to-end encrypted cloud backup, therapist dashboard, community board library |

---

## Tech Stack

| Layer | Choice | Why |
|---|---|---|
| Framework | Flutter | Single codebase, iOS + Android |
| Database | Drift (SQLite) | Offline-first, type-safe, generated queries |
| State | Riverpod | Predictable, testable, no BuildContext leaks |
| TTS | flutter_tts (native) | Free, offline, no API key |
| Symbols | ARASAAC API | Free, no auth, CC BY-NC-SA, 30k+ pictograms |
| Cloud sync | Supabase (optional, planned for after v1.0) | Opt-in and end-to-end encrypted; Sprout works fully without it |

---

## Getting Started

### Prerequisites
- Flutter SDK 3.0+
- Dart 3.0+
- Xcode + CocoaPods (iOS)  or Android Studio (Android)

### Setup

```bash
git clone https://github.com/sproutaac/app.git
cd app

# Install dependencies
flutter pub get

# Generate Drift database code
dart run build_runner build

# Run on iOS simulator
flutter run -d "iPhone 17 Pro"

# Run on Android emulator
flutter run -d emulator-5554
```

---

## Project Structure

```
lib/
├── main.dart                        # Entry point, ProviderScope, OnboardingGate
├── constants/
│   └── app_theme.dart               # Design system, Fitzgerald Key colors
├── models/
│   ├── database.dart                # Drift schema (profiles, boards, cells, usage, prediction)
│   └── pending_favorites.dart       # Setup's favorites waiting in Edit Mode's tray
├── onboarding/
│   ├── onboarding_flow.dart         # OnboardingGate + OnboardingFlow (PageView)
│   ├── onboarding_provider.dart     # State: name, age, template, access method
│   ├── onboarding_widgets.dart      # Shared step UI components
│   └── steps/
│       ├── step_welcome.dart        # Green gradient splash
│       ├── step_profile.dart        # Name + age range + access method
│       ├── step_template.dart       # Starter board picker with mini grid preview
│       ├── step_personalize.dart    # Favorite symbol search
│       ├── step_pin.dart            # Choose a caregiver PIN
│       └── step_done.dart           # Creates profile + board + cells in DB
├── services/
│   ├── tts_service.dart             # flutter_tts wrapper, per-child voice settings
│   ├── pin_store.dart               # Edit Mode PIN as a salted hash
│   ├── card_style.dart              # A new button's default color (starter boards, word type)
│   ├── contrast.dart                # White or dark text, whichever reads better
│   └── symbol_service.dart          # ARASAAC API + local disk cache
├── screens/
│   ├── home/
│   │   └── profile_selection_screen.dart  # Who's communicating today?
│   ├── communication/
│   │   └── communication_screen.dart      # Main board view, sentence bar, prediction strip
│   └── editor/
│       ├── editor_screen.dart             # PIN gate, editable grid (drag to move/swap), favorites tray
│       └── cell_editor_sheet.dart         # Add/edit/delete a single cell
└── widgets/
    ├── grid/
    │   └── communication_grid.dart  # AAC grid, tap animation, switch scanning (off until v0.4)
    └── symbol/
        └── symbol_picker.dart       # Reusable symbol search widget (onboarding + editor)
assets/
└── templates/
    ├── little_communicator.json     # OBF 3×3 starter board (ages 2–4)
    ├── growing_voice.json           # OBF 4×4 starter board (ages 4–7)
    └── big_talker.json              # OBF 5×5 starter board (ages 7+)
```

---

## Testing

**369 tests · all passing · 93% line coverage** (excluding generated code)

Run the full suite:

```bash
flutter test
```

Run with coverage:

```bash
flutter test --coverage
genhtml coverage/lcov.info -o coverage/html && open coverage/html/index.html
```

### Strategy

| Layer | Tool | Location |
|---|---|---|
| Unit — models, services, state | `flutter_test` + `mocktail` | `test/unit/` |
| Widget — screens and widgets | `flutter_test` + `mocktail` | `test/widget/` |
| App smoke test | `flutter_test` | `test/widget_test.dart` |

**Unit tests** exercise logic in isolation with no Flutter rendering:
- `database_test.dart` — all Drift queries (profiles, boards, cells, usage, prediction) against an in-memory SQLite database
- `symbol_service_test.dart` — ARASAAC API, disk cache, offline fallback; Dio is mocked
- `onboarding_provider_test.dart` — `OnboardingNotifier` state transitions, `AgeRange`, `StarterTemplate`
- `aac_symbol_test.dart` — `AacSymbol` JSON serialisation and `fromArasaacJson` parsing
- `profile_photo_test.dart` — setting, replacing and removing a profile photo from Edit Mode, adding one in setup, cancelling, a missing photo falling back to the letter, and never deleting files outside the app folder
- `layout/layout_audit_test.dart` — every screen at 9 real device sizes (phones upright, tablets both ways, with safe areas and the keyboard): fails on anything clipped, a board or Edit Mode cell under 60 pt (also with the favorites tray showing), or the cell editor's label field hidden by the keyboard
- `layout/screenshots_test.dart` — screenshots of every screen at 7 sizes with the app's real fonts; skipped unless `SCREENSHOTS_DIR` is set
- `orientation_test.dart` — phones locked upright, tablets free, the 600 pt line
- `migration_test.dart` — real schema version 1 and 2 database files upgraded to version 3: the prediction setting arrives off, favorites arrive empty, and every row is kept
- `profile_pin_test.dart` — each profile's own PIN: deleting a profile from the home screen (wrong PIN, Cancel, what's removed and kept), Edit Mode opening only with that profile's PIN and changing it, and setup's PIN step
- `readable_text_test.dart` — readable text on each button color, whatever was stored
- `pin_store_test.dart` — one PIN per profile, the device's earlier PIN for profiles from before, the PIN stored only as a salted hash, a v0.1.x PIN moved over once (and never read again), a denied Keychain read leading to a new PIN, letter PINs, and where each platform keeps it
- `card_style_test.dart` — a new button's color: starter-board words, each ARASAAC word type, people by category, and readable text
- `arrange_board_test.dart` — swapping and moving buttons (nothing else moves, Undo), replacing a word with a favorite (keeps spot and color, drops the old photo and spoken text), and the favorites stored with a profile
- `backup_service_test.dart` — backup → restore round trips across two databases covering every table (ids, cell positions, navigation links, photos), Add mode id remapping, rejected files (not a zip, wrong format, newer version, damaged, paths outside `images/`), a failed restore changing nothing, and the OBF copy

**Widget tests** render complete screens in a headless Flutter environment with Riverpod providers overridden by in-memory fakes:
- `profile_selection_test.dart` — empty state, profile cards, adding a profile through setup (closing it, asking before leaving partway, blank answers each time)
- `communication_screen_test.dart` — sentence bar, speak/backspace/clear cells, speak-all, no-board/empty-board placeholders
- `communication_grid_test.dart` — tap actions (speak, navigate, backspace, clear), invisible cells
- `editor_test.dart` — PIN set/verify flow (including Enter-key submit), Done button pop, tap empty slot / filled cell to open `CellEditorSheet`, new/edit cell, save, delete confirmation, action type switching
- `editor_screen_test.dart` — additional `_EditableGrid` / `_EditableCell` unit scenarios, and an old letter PIN unlocking
- `editor_arrange_test.dart` — dragging to swap and move (press and hold on touch, mouse drag on the Mac), Move or swap by tapping, Cancel, the favorites tray (drag, tap, replace confirmation, Not now), Add a word (from an empty spot and from the bar, with its default look) and Undo
- `tts_service_test.dart` — `TtsService` platform channel interactions
- `symbol_picker_test.dart` — search states: spinner, no results, results, selection, offline error
- `onboarding_test.dart` — `OnboardingGate` gating logic (complete, not complete, error, loading)
- `communication_screen_test.dart` also covers the prediction strip: suggestions after a tap, tapping one (spoken like its button, learned, counted), screen-reader labels, the strip keeping its height before the first word, the live on/off switch, and what the model does and doesn't learn
- `backup_flow_test.dart` — Edit Mode's word predictions switch, backup reminder and menu, cancelled shares, restore preview, Replace confirmation, bad files, and restoring on a new device from the welcome screen
- `onboarding_steps_test.dart` — all five onboarding steps + shared UI components (`OnboardingStepShell`, `OnboardingHeading`, `OnboardingContinueButton`); covers `step_profile`, `step_template`, `step_personalize`, `step_done`, `onboarding_widgets`

**Notable decisions:**
- Drift databases are created with `AppDatabase.forTesting(NativeDatabase.memory())` so every test gets a fresh, isolated schema.
- `TtsService` and `SymbolService` are replaced with `mocktail` mocks; no network calls are made during tests.
- `FlutterSecureStorage` is mocked via `TestDefaultBinaryMessengerBinding.setMockMethodCallHandler` in `test/helpers/test_helpers.dart`.
- Widgets with `AnimationController` use `pump(Duration)` instead of `pumpAndSettle()` to avoid timeouts.
- `StepProfile` uses `tester.binding.setSurfaceSize(const Size(800, 1100))` to prevent layout overflow in the default test viewport.
- The EditorScreen PIN dialogs go through `PinStore`, tested with the mocked `flutter_secure_storage` channel (a PIN saved the v0.1.x way) and `SharedPreferences.setMockInitialValues`; `pin_store_test.dart` swaps in in-memory backends.

---

## Releasing

1. Add the version's section to [`CHANGELOG.md`](CHANGELOG.md) (`## vX.Y.Z — Title`) and set `version:` in `pubspec.yaml` and `appVersion` in `lib/constants/app_info.dart`.
2. Tag it: `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. The [release workflow](.github/workflows/release.yml) tests and builds the macOS app, publishes the GitHub release with that changelog section as its notes and `SproutAAC-vX.Y.Z-macos.zip` attached, makes the `release/vX.Y.Z` branch and closes the milestone. To check a build and the notes without releasing, run it by hand from the Actions tab.
   - **If the macOS job sits queued for more than about 10 minutes** (GitHub's Mac runners sometimes never pick a job up), cancel and re-run it from the Actions tab. If it's still stuck, cancel it and build the release on a Mac instead: `FLUTTER=~/development/bin/flutter tool/release_macos_local.sh vX.Y.Z`. The script builds from a clean checkout of the pushed tag with the pinned Flutter version, runs the tests, and publishes the release with the same notes and zips. Add `--dry-run` to build without publishing.
4. Update everything that describes the app, checking each claim against the code: [sproutaac.org](https://github.com/sproutaac/website) (roadmap cards, FAQ, accessibility cards, JSON-LD version, `llms.txt`), the [org profile](https://github.com/sproutaac/.github/blob/main/profile/README.md), this README's features and roadmap, and the milestone descriptions. Then request re-indexing in Google Search Console so search results and AI overviews catch up.

iPad, iPhone and Android builds come with v1.0, when TestFlight and Play testing are set up ([#14](https://github.com/sproutaac/app/issues/14), [#15](https://github.com/sproutaac/app/issues/15)). The macOS app isn't notarized until then either.

## Brand & app icon

The three-leaf sprout is the official Sprout AAC logo and app icon. The iOS, Android, and macOS launcher icons are generated from the master files in [`sproutaac/.github/brand`](https://github.com/sproutaac/.github/tree/main/brand) (`app-icon/`). Regenerate them from there rather than editing the PNGs in `ios/`, `android/`, or `macos/` by hand. The public brand guide is at [sproutaac.org/brand](https://sproutaac.org/brand).

---

## Contributing

Sprout is built with the AAC community. We especially welcome:
- **SLPs** — clinical expertise on vocabulary, motor planning, and board design
- **AAC users and families** — lived experience that no spec can replace
- **Developers** — Flutter, accessibility, offline-first architecture
- **Translators** — AAC must be accessible across languages

Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a PR.

Join the conversation: [OpenAAC Discord](https://discord.gg/TEH8uxh)

---

## License

GPL v3 — free to use, fork, and build upon. Any app built on Sprout must also be open source. See [LICENSE](LICENSE).

---

## Funding

Sprout is funded by grants and donations. We will never charge families.

If you're an organization that wants to support this work, email [hello@sproutaac.org](mailto:hello@sproutaac.org). Donation links coming once we launch.

---

## Acknowledgements

- [OpenAAC](https://www.openaac.org/) for the Open Board Format standard
- [ARASAAC](https://arasaac.org/) for the free pictogram library (CC BY-NC-SA 4.0)
- [Cboard](https://www.cboard.io/) for demonstrating what's possible with open-source AAC
- Every SLP and family who gave their time and feedback
