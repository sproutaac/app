# Changelog

What changed in each release of Sprout AAC. The release workflow publishes a version's section as its GitHub release notes, so every release needs one before it's tagged. Each section starts with `## vX.Y.Z — Title`; the title becomes the release name.

## v0.3.0 — Sharing (in development)

In active development. This section grows as work lands; its title is final when the release is tagged.

### Fixed
- **Setup no longer offers input methods that don't work yet.** Switch access (coming in v0.4) and eye gaze (after v1.0) are shown greyed out, and tapping one says when it's coming. Profiles that picked switch access in an earlier version use touch until switches can select, instead of a moving highlight nothing could select ([#55](https://github.com/sproutaac/app/issues/55))
- The scanning groundwork for v0.4 now steps only through buttons the child can see, in reading order, and can't break on a board with no buttons. Thanks to codeman101 for the report on [#21](https://github.com/sproutaac/app/issues/21) ([#55](https://github.com/sproutaac/app/issues/55))

## v0.2.0 — Backup, predictions and easier editing

Free, open-source AAC app for children with autism, cerebral palsy, and developmental delays. This release runs on macOS; iPad, iPhone and Android test builds come with v1.0.

### Added
- **Back up and restore everything** from Edit Mode's menu: profiles, boards and button positions, voice and access settings, photos and word-prediction data, in one `.sprout` file you save or share. Restore previews the file first, then replaces what's on the device or adds its profiles alongside. A new device can restore from the welcome screen ([#18](https://github.com/sproutaac/app/issues/18))
- **Word prediction strip**: a row of large suggested next words between the sentence bar and the board, learned on the device from what the child says. Tapping one says it the way its button would. Off by default; turn it on per child in Edit Mode's menu. It always keeps its space, so buttons never move ([#19](https://github.com/sproutaac/app/issues/19))
- **Profile photos**, so each child can find their own board on a shared device. Take or choose one in setup or from Edit Mode's menu ([#43](https://github.com/sproutaac/app/issues/43))
- **Move and swap buttons in Edit Mode.** Drag a button onto another to swap them, or onto an empty spot to move it (press and hold first on touch screens). Or tap "Move or swap" in the button's editor, then tap where it should go. Undo is one tap away. Buttons still never move unless a caregiver moves them ([#45](https://github.com/sproutaac/app/issues/45))
- **Favorites from setup reach the board.** The up-to-3 favorites picked during setup used to be dropped; now Edit Mode shows them above the board. Drag one onto the button it should replace or an empty spot, or tap it and then a spot. Replacing a word asks first ([#46](https://github.com/sproutaac/app/issues/46))
- **Add a word in two taps.** In Edit Mode, tap an empty spot (or Add a word in the bar), search, and pick a picture: the button is made with the right color for its kind of word, the way setup builds boards. Fine-tune it afterward in Edit Cell ([#48](https://github.com/sproutaac/app/issues/48))
- **A PIN for each profile.** Setup's last step asks the caregiver to choose one, Edit Mode's menu can change it, and a profile can be deleted from the home screen with its PIN (after offering a backup) ([#52](https://github.com/sproutaac/app/issues/52))
- **Adding a profile goes through setup**, like the first run, so it gets a starter board, favorites, a photo and its PIN instead of an empty board ([#53](https://github.com/sproutaac/app/issues/53)). Its Welcome screen can restore a backup alongside the profiles already there ([#50](https://github.com/sproutaac/app/issues/50))
- **macOS builds attached to every release automatically** ([#20](https://github.com/sproutaac/app/issues/20))

### Changed
- **Fits phones and tablets.** Checked on 9 device sizes; onboarding scrolls on short screens, phones stay upright so buttons stay at least 60 pt, and tablets turn freely ([#16](https://github.com/sproutaac/app/issues/16))
- **Changing a button's picture comes first in Edit Cell**: the current picture, big, with Change picture. Picking a new symbol changes the word to match unless you typed one, and saving confirms it ([#47](https://github.com/sproutaac/app/issues/47))
- **A warmer look.** The home screen has a green header and gives each child their own color, on their card and behind their letter, so a child who can't read yet can find their board by color. The board sits on cream with a line in the child's color under the sentence bar, and Speak stands out when there are words. Edit Mode shows whose board it is ([#54](https://github.com/sproutaac/app/issues/54))
- **Edit Mode opens faster** and shows each button's own photo, using the symbols the board already saved ([#43](https://github.com/sproutaac/app/issues/43))

### Fixed
- **Edit Mode's buttons fill their squares** instead of showing as thin strips ([#16](https://github.com/sproutaac/app/issues/16))
- **Long single words fit** instead of breaking mid-word, like "bathroo / m" ([#16](https://github.com/sproutaac/app/issues/16))
- **Readable text on every button.** The starter boards put white text on light colors (2.5:1 on the green "want"). Each button's text is now white or dark, whichever has more contrast with its color, on existing boards too ([#51](https://github.com/sproutaac/app/issues/51))
- **Edit Cell saves the color you choose.** Since v0.1.0 every color saved from Edit Cell came out near-black ([#49](https://github.com/sproutaac/app/issues/49))
- **The Edit Mode PIN takes digits only** ([#42](https://github.com/sproutaac/app/issues/42))
- **No Keychain password prompt on the Mac** when opening Edit Mode after an update. The PIN is now kept as a salted hash in the app's own storage on macOS, and in secure storage on iPad, iPhone and Android, instead of as plain text ([#44](https://github.com/sproutaac/app/issues/44))

**Upgrading from v0.1.x** keeps everything: the app updates its database in place, and word predictions start off. The Edit Mode PIN moves over too, and every profile keeps it until you change it; on the Mac, macOS may ask for your login password one last time when you first open Edit Mode. A PIN with letters from v0.1.x still works.

## v0.1.1 — Fixes

Bug fixes for v0.1.0. Free, open-source AAC app for children with autism, cerebral palsy, and developmental delays.

### Fixed
- **Symbol search works in the macOS build.** It returned "No symbols found" for everything because the release build couldn't reach the network ([#10](https://github.com/sproutaac/app/issues/10))
- **Starter board previews show the right colors** in setup ([#11](https://github.com/sproutaac/app/issues/11))
- **The app is called "Sprout AAC"** on macOS and iOS, not `sprout_aac` ([#12](https://github.com/sproutaac/app/issues/12))
- **"Open the board" works right after setup.** Before, a fresh install stayed on "board is ready" until you restarted the app ([#36](https://github.com/sproutaac/app/issues/36))
- **The editor unlocks on macOS after you set a PIN.** Before, it stayed blank ([#37](https://github.com/sproutaac/app/issues/37))
- **The whole board fits on landscape screens**, like a rotated iPad or a wide window. Buttons keep their places; only their size changes ([#38](https://github.com/sproutaac/app/issues/38))
- **The board never shifts.** Word suggestions had started appearing above the board and pushed every button down. They're held back for v0.2, where they'll have their own fixed space ([#39](https://github.com/sproutaac/app/issues/39), [#19](https://github.com/sproutaac/app/issues/19))
- **No more "I I want".** On Growing Voice and Big Talker, which have their own "I" button, want, like, feel, have and don't now say just their word ([#40](https://github.com/sproutaac/app/issues/40))
- **A pencil icon instead of an emoji** in the editor header ([#41](https://github.com/sproutaac/app/issues/41))
- **Real screenshots on [sproutaac.org](https://sproutaac.org/#screenshots)** ([#13](https://github.com/sproutaac/app/issues/13))

**Boards you already made** keep their wording. To change "I want" to "want" on an existing board, open the editor, tap the button and clear its **Speak text**.

### Quality
- 206 tests passing, 89% line coverage (excluding generated code)
- `flutter analyze`: 0 issues
- CI runs analyze + test on every push and PR
- Every fix above was checked by driving the macOS release build

### Downloads
- **macOS**: `SproutAAC-v0.1.1-macos.zip` below. It's an unsigned build: right-click → Open on first launch (or `xattr -cr` the .app), since it isn't notarized yet
- **iOS**: not distributed yet (TestFlight comes in [v0.2](https://github.com/sproutaac/app/milestone/2)); build from source with `flutter build ios`, iOS 17+
- **Android**: not yet supported; Play internal testing comes in v0.2

### Next
[v0.2](https://github.com/sproutaac/app/milestone/2): iPad and iPhone through TestFlight, Android through Play testing, a tablet layout pass, a beta with families and SLPs, local backup and restore, and the word prediction strip.

**Full changes:** https://github.com/sproutaac/app/compare/v0.1.0...v0.1.1

## v0.1.0 — MVP

> **Rebuilt 2026-10-10** with the official Sprout app icon (the original build shipped with Flutter's placeholder icon). Same v0.1.0 source otherwise: no code changes.

First MVP release. Free, open-source AAC app for children with autism, cerebral palsy, and developmental delays.

### What's in this release
- Multi-child profiles
- Customizable symbol boards (3×3 to 5×5), motor-planning stable — cell positions never move once set
- ARASAAC symbol search with offline disk cache
- Native offline text-to-speech (no API key, no internet required)
- PIN-gated caregiver edit mode
- On-device word prediction (bigram model, per-child)
- 5-step onboarding flow

### Quality
- 192 tests passing, 91.1% line coverage
- `flutter analyze`: 0 issues
- CI runs analyze + test on every PR
- Verified building clean on Xcode 27 / iOS 17+ simulator and macOS, including a full run through the native Xcode build (not just the Flutter CLI)

### Downloads
- **macOS**: `SproutAAC-v0.1.0-macos.zip` below — unsigned build, right-click → Open on first launch (or `xattr -cr` the .app) since it isn't notarized yet
- **iOS**: not yet distributed (needs an Apple Developer account for TestFlight/App Store — build from source via `flutter build ios`, deployment target 17.0+)
- **Android**: not yet supported — platform not added to this release

### Known gaps (tracked for future versions)
- "Import an existing board" is a stub in onboarding (OBF import ships in v0.2)
- No Android target yet
- A couple of harmless deprecation warnings remain from third-party plugins (`image_picker_ios`, `flutter_tts`, `file_selector_macos`) — upstream issues, not in this app's code; `flutter_tts`'s is only fixed in its 4.x major version, which is a real API migration deferred to a future release
