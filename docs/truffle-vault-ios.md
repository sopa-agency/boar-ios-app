# Boar Avatars (the Truffle Vault) on iOS

Study and plan, 2026-11-10, against `rferrari/boar-app` at `Fixtures/SOURCE_SHA`. Steps 1 (the engine) and 2 (counting,
see [Step 2 as built](#step-2-as-built-counting-2026-11-11)) are merged; steps 3 (the art) and 4 (the screens) are
built, see [Step 3 as built](#step-3-as-built-art-2026-11-12) and [Step 4 as built](#step-4-as-built-screens-2026-11-12);
step 5 (the themes) and step 6 (the app icons, off like Android) too, see [Step 5 as built](#step-5-as-built-themes-2026-11-12)
and [Step 6 as built](#step-6-as-built-app-icons-2026-11-12). The UI
says **Boar Avatars**, and the switch that turns them on says **Boarverse**; the Android code still says vault and truffle,
and so does this plan when it names code.

## What Android has

| Piece | Android file | Size |
|---|---|---|
| Rules: facts → which avatars unlock | `engine/.../vault/Vault.kt` | 185 lines, pure Kotlin |
| Rule tests | `engine/src/test/.../vault/VaultTest.kt` | 11 tests |
| Counting on the phone, storage, "new avatar" events, equip | `app/.../appearance/TruffleVault.kt` | 167 lines |
| Grid, avatar picker, theme picker, toast, entry row | `app/.../ui/appearance/VaultScreen.kt` | 184 lines |
| Extra themes (Tactical Red, Hacker Green, Stealth Mono, Nomad Moss, Quantum Cyan, Solarpunk Gold, Paper) | `app/.../ui/theme/ExtraThemes.kt` | 82 lines |
| Launcher icon switch (activity aliases) | `appearance/IconSwitcher.kt`, `src/launcherIcons/` | 43 lines + 40 adaptive icons |
| Art: id → avatar drawable + alias, generated | `appearance/TruffleArt.kt`, `art/icons/truffles.json`, `art/icons/hires/` (512 px webp) | 40 boars, 2.3 MB hi-res |
| Copy | `strings_native.xml` (`native_vault_*`, `native_rule_*`, `native_truffle_*`), EN + PT | 102 strings each |

**41 avatars, 49 rules** (Android 2.2.0). Each avatar has one rule (`Vault.RULES`, ordered like `truffles.json`); 8 rules
(`ALWAYS`, `CHATS_100`, `EVAL_SHARED`, `EXPORT`, `ANSWERS_10`, `ANSWERS_1000`, `EVAL_RUNS_5`, `AIRPLANE_DAYS_14`) are defined
but no avatar uses them today. Nothing comes free since Dec 8: `tactical` was `ALWAYS`, it is a plugin's first answer now. `mascot`
(BOAR's own brand_pfp, "Classic Boar", art used whole through the roster's `file`) is the first avatar, earned with the first
answer; `cosmo` comes at five. Answers unlock at 1, 5, 15, 30, 50, 100 and 500; Totem and Tensor count packs added after setup
(`addedPacks`); Snow is answers from three plugins, Atomic a Designer picture. `fomo_unicorn` is `ALL_OTHERS`: decided in
`apply`, it unlocks in the same pass as the last other avatar. Avatars unlocked together share one message ("Unlocked: A, B").

**Facts** (all counted on the phone, never sent): answers, sourced answers, offline answers, answers between 02:00 and
03:59, Deep Research runs, evaluation runs and shares, chats, documents, exports, packs, Hugging Face models, best tok/s,
voice used, asked in Portuguese, PIN on, theme changed, Advanced tweaks changed, source build, de-Googled phone, Daily
Quiz right answers and days, days used, days opened in airplane mode. Day lists are ISO dates, distinct, sorted, at
most 64; a streak counts days in a row ending today or yesterday.

**Stored** in `settings.json` under `truffleVault` (`{facts, unlocked: {id: epochMs}, themes: {id: epochMs}}`, unknown
keys ignored, junk → empty state) and `iconId` (the equipped boar, null = BOAR's own). The Boarverse switch is a
separate preference (`vault/experimental.on`), off by default.

**Flags.** `EXPERIMENTAL_FEATURES` (build): shows the Boarverse switch at the bottom of Advanced tweaks, next to Boar
Labs. `SWITCH_SHOWN` (code, true since Oct 24). `TRUFFLE_LAUNCHER_ICONS` (build, **off** by default): the equipped boar
also becomes the launcher icon. With Boarverse off, facts are still counted, so turning it on later finds avatars
waiting; but no toast, no picker, BOAR's own avatar, and only the open themes.

**Where it shows when on:** Settings → Display (avatar row under the theme chips, extra themes in the chips, "N more
themes are unlocked by Labs and avatars"), Settings → Boar Avatars section (the way into the grid), the grid (unlocked
in color with name and date or "Equipped", locked as a near-black silhouette with "?" and the rule's clue), a toast
"New avatar unlocked: X" with Equip, and the equipped boar in place of the mascot: chat header, empty chat, each answer,
drawer header.

**Themes.** Tactical Red opens with Boarverse on; Paper with the `snow` avatar; the other five are granted by labs
(`grantTheme`; on Android only the benchmark activity grants them all today). Each extra is Moonlight with an accent and a
surface mixed by Compose's `lerp`, which mixes in Oklab. Paper is written out whole.

## What carries over 1:1

- **The rules engine** (`Vault`, `Facts`, `Rule`, `RULES`, `State`, `apply`, `Days`, `isNight`) as Swift in
  `Sources/BoarCore/Vault.swift`: no platform code in it. Dates as `yyyy-MM-dd` strings with a Gregorian calendar in the
  phone's time zone (what `LocalDate.now()` gives). Same JSON (`settings.json` → `truffleVault`, `iconId`), so the shape
  matches what Android stores and the iOS app's `KeyValueStore` already speaks.
- **All 40 avatars and their order, names and clues** (EN + PT from `strings_native.xml`, into `Localizable.xcstrings`).
- **The screens**: grid, picker, theme chips, toast, entry row, Boarverse switch in Advanced → Experimental (iOS already
  has `LabsBuild.experimental` and the Labs switch there).
- **Most counters** have an iOS twin already: answers/sourced/Deep Research (chat), evaluations and share
  (`EvalShareMenu`), documents and export (`ExportedFile`, Press), packs, Hugging Face models (`HfBrowser`), tok/s,
  voice (`VoiceInputController`), Portuguese (the routing's language), theme and tweaks changes, Daily Quiz
  (`DailyQuizLab` exists; it would start counting `quizRight`/`quizDays` and its copy would get Android's "Right answers
  unlock Boar Avatars." back), days used.

## What changes on iOS

- **Launcher icon:** `UIApplication.setAlternateIconName` instead of activity aliases. iOS shows its own "You have
  changed the icon" alert and only allows it in the foreground, so the switch happens at Equip, not when the app leaves
  the screen. 40 alternate icon sets (1024 px, built from `art/icons/hires/<id>.webp` on `ic_bg_<id>` from
  `truffle_colors.xml`, like Android's adaptive icon) listed in `ASSETCATALOG_COMPILER_ALTERNATE_APP_ICON_NAMES` only when
  the flag is on; off (Android's default), the boars stay inside the app and the icons aren't shipped. The Mac app can
  only change the Dock icon while running (`NSApp.applicationIconImage`): leave it out there.
- **PIN → app lock.** `pinOn` is iOS's lock (`AppLock`, Face ID / passcode); the clue says "Lock BOAR" instead of
  "with a PIN" (same change setup's guide made).
- **Airplane mode:** iOS has no API for it. Closest honest signal: opened with no network at all
  (`NWPath.status == .unsatisfied`, which `SystemStatus` already watches). Four avatars use it (nomad, ice, snow,
  tactical_ii); their clues will say "no network" instead of "airplane mode". **Decided 2026-11-11 (Biel):** a day
  counts in `airplaneDays` when BOAR is opened with no network at all; the clue wording comes with the UI.
- **Source build** (`hacker`): Android checks the APK isn't signed with BOAR's release key. iOS: the build isn't from the
  App Store or TestFlight (`AppTransaction.shared` → `environment == .xcode`, or a debug build). Same meaning: built it
  yourself. **Decided 2026-11-11 (Biel):** a DEBUG build, or `AppTransaction.shared` reporting `.xcode`; asked once per
  launch in the background, and an error (offline, no receipt) counts nothing. On the Mac, a build with no App Store
  receipt isn't asked (asking may open the App Store's sign-in).
- **Speed** (`quantum` FAST_15, `volcanic` FAST_8): Android only has on-device engines. iOS's "Mac on your network"
  engine would count the Mac's speed, so a remote answer gives no speed; Apple's model runs on the device and counts.
- **Erase All Data** (Android's "clear app data") empties the vault and the Boarverse switch; Reset settings keeps them.
- **De-Googled** (`stealth`): no iOS equivalent (every iPhone is "de-Googled"). Options: (a) unlock it on every iPhone
  at first open, like `tactical`; (b) keep it locked forever on iOS (the unicorn would then be unreachable); (c) a
  different iOS rule (e.g. Lockdown Mode, which has no public API either). **Recommendation: (a)**, with an iOS clue,
  and tell Android so the decision is shared. **Decided 2026-11-11 (Biel): (a).** Every iPhone and Mac counts as
  de-Googled (`degoogled = true` at every open), so `stealth` unlocks at the first open like `tactical` (but, unlike
  `tactical`, it is announced). Android still to be told.
- **Offline answers:** "no validated internet" on Android → `NWPath.status != .satisfied` on iOS (what the chat's
  ONLINE pill already uses).
- **Picture of a locked avatar:** Android's color matrix → SwiftUI `.colorMultiply(.black)` + a near-black tint, or a
  silhouette pre-rendered by the import script. Same look either way; to be checked against an Android capture.
- **Toast:** iOS has no Android-style toast in the app yet; a small banner at the top (like the chat's other banners)
  with an Equip button, announced to VoiceOver.

## Proving parity (the golden part)

The build host has no JVM, so Android can't be run here to dump expected states (same limit as the Daily Quiz's
`KotlinRandom`). Instead:

1. **Port `VaultTest.kt` test for test** (`Tests/BoarCoreTests/VaultTests.swift`), the way the labs' Kotlin tests were.
2. **Roster check:** copy `art/icons/truffles.json` into `Fixtures/vault/` (via `sync-reference.sh`) and assert
   `Vault.rules` keys equal its ids in order, as Android does.
3. **Rule table check:** a small script (`scripts/check-vault-rules.py`) reads `.ref/.../vault/Vault.kt` and asserts that
   every `Rule(...)` threshold and every `"id" to Rule.X` pair matches the Swift file. Re-run after each
   `sync-reference.sh`, so a rule changed on Android fails here.
4. **JSON compatibility:** decode a state written by Android (the test's own JSON strings plus one with unknown keys).
5. **Theme colors:** Compose's Oklab `lerp` ported and checked against values computed by Android (any machine with a JDK
   can run one unit test that prints the six derived palettes into a fixture). Until then the extra themes stay out.

## Plan and estimate

Each step is one branch/PR, behind the Boarverse switch (off by default) so main never shows half of it.

1. **Engine + tests** (steps 1–4 above): ~2 h. No UI. *(Tonight's item 5, if time allows.)*
2. **Counting**: `TruffleVault` service in `BoarServices`, `onOpen` at launch and on foreground, `answered` after each
   answer, and the ~12 one-line `record { }` calls (theme, tweaks, documents, export, eval run/share, HF model, voice,
   quiz). ~3 h, plus a debug `-uiVault <state>` to seed states for captures and the XCUITest. The engine's `fresh`
   includes `tactical`; like Android (`TruffleVault.kt`), the service drops `ALWAYS` avatars before announcing.
3. **Art import**: extend `import-icon-pack.py` (or a new `import-truffles.py`) for 40 avatar imagesets from the hi-res
   webp (HEIC/PNG), and the silhouettes. ~1 h. Adds ~2–3 MB. *(Built as loose HEIC files, no silhouettes: see step 3
   as built.)*
4. **UI**: Boarverse switch, grid, avatar picker, toast, equipped boar in `Mascot` (chat header, empty chat, answers,
   sidebar). Captures EN/PT, light/dark, iPhone 13 and 17; XCUITest for switch → grid → equip. ~4 h.
5. **Extra themes**: Oklab lerp, the six derived palettes + Paper, `ThemeChoice` listing them only while Boarverse is on
   and the avatar/grant is there. Needs that fixture first. ~2 h.
6. **Launcher icons** (flag off, like Android): 40 alternate icon sets, build setting, `setAlternateIconName`. ~2 h, and
   checked on the iPhone.

About **two nights** of work in total, plus Biel's two decisions (airplane mode, de-Googled; both made 2026-11-11) before step 2 and the theme
fixture before step 5.

## Step 2 as built (counting, 2026-11-11)

`App/Sources/Services/TruffleVault.swift` (main actor, `@Observable`, owned by `BoarServices`) stores
`Vault.toJson(state)` under `truffleVault` as a JSON object (`AppSettings.truffleVault`, Android's shape). `record`
applies `Vault.apply` with today and now in ms, saves only on a change, and queues new avatars for the message while
Boarverse is on, dropping `ALWAYS` (Android line 59). Boarverse is stored in the app's defaults as
`vault.experimental.on` (Android: prefs "vault", `experimental.on`), off, with no switch yet. The fact updates are pure
(`Vault.Counting` in BoarCore, tested in `VaultCountingTests`); the network, clock, lock, files and App Store are read in
the app. DEBUG `-uiVault <json>` stores a state before the vault opens (`DebugLaunch`).

| iOS | Android |
|---|---|
| `AppModel.checkVault` (launch, `didBecomeActive`, leaving Models) → `onOpen` | `BoarServices.checkVault`, `MainActivity` start and leaving "models" |
| `AppLock.enable` → `pinOn` | `MainActivity` PIN setup `onDone` → `checkVault` |
| `ChatController.answer` after the answer is saved → `answered` | `ChatViewModel` after `upsertMessage` |
| `AppModel.setTheme` (Settings → Display and setup's theme page) → `themeChanged` | `SettingsScreen` (2 places), `SetupGuide` |
| `EngineTweaksScreen.save`, non-Auto → `tweaksChanged` | `SettingsScreen` TweaksSection `save` |
| `DocumentsController.run` after an import → `documents += files` | `DocumentsViewModel.import` |
| `DocumentsController.exportFile` → `exports += 1` | `DocumentsViewModel.exportIntent` |
| `EvaluationController.start`, a screen run that wasn't stopped → `evalRuns += 1` | `EvaluationViewModel.run` |
| `ModelsController.hfAdd` → `hfModels = max(…, discovered)` | `ModelsViewModel.hfAdd` |
| `VoiceInputController` (dictation that heard words) → `voice` | `VoiceInput.onResults` |
| `DailyQuizLab` pick → `quizRight`, `quizDays` (the quiz's day) | `DailyQuizLab` (labs plugin) |

Offline answers: no satisfied path, what the ONLINE badge shows. Night: `Vault.isNight(hour:)` with the local hour.
A no-network day: the path status at open is `.unsatisfied` (at launch it waits up to 2 s for the monitor's first report).

Differences and what's left out, on purpose:

- **`evalShares` is never counted:** Android uploads a run to BOAR's results service (`ResultsSharing`) and counts a
  successful upload; iOS only exports files through the share sheet, which is not that. `EVAL_SHARED` has no avatar.
- **Setup's file import** (`SetupViewModel`, documents): iOS setup has no files page; documents come only from Knowledge.
- **Bench requests** (debug builds' `Documents/eval/requests`) don't count evaluation runs, as Android's `BenchActivity`
  doesn't. Its `grantTheme` waits for the extra themes (step 5).
- **Also on return to the foreground:** iOS checks the vault whenever BOAR becomes active, Android only at start and
  after Models or PIN setup. It saves only on a change, so a return the same day writes nothing.
- **Exports** count when the share sheet asks for the file (iOS makes it lazily), not when the sheet opens.
- **Dictation** counts when words were heard, also when sending cuts the dictation short (Android's recognizer ends by
  itself and reports `onResults`).
- The Daily Quiz's "Right answers unlock Boar Avatars." copy, the clues, `equip`, the launcher icon and the toast come
  with the UI (step 4).

## Step 3 as built (art, 2026-11-12)

`scripts/import-truffles.py` reads the roster (`Fixtures/vault/truffles.json`) and each boar's 512 px
`art/icons/hires/<id>.webp` from the boar-app clone at `Fixtures/SOURCE_SHA` (Android ships the same art at 256 px in
`drawable-nodpi`, too soft for a ~165 pt grid cell at 3x), and writes `App/Resources/Boars/truffle_<id>.heic` (sips,
quality 85: no visible difference from the WebP at 1:1). 40 files, 2.2 MB, in both apps' bundles. `TruffleArt.image(id)`
(`App/Sources/Theme`) loads them, with an `NSCache` the system empties under memory pressure. Rerun the script after
`sync-reference.sh` when Android's roster or art changes.

- **Not in the asset catalog:** actool keeps every HEIC as is *and* a decoded 16-bit copy for old systems, whatever
  `compression-type` says (checked: automatic, lossy, gpu-optimized-smallest), so the catalog came to 12 MB.
- **No silhouette files:** Android's `SILHOUETTE` matrix zeroes the colors and adds (18, 18, 24); the art is opaque, so
  a locked avatar is a flat square of that color with "?" on it. The view draws it (step 4), and the art of a locked
  avatar isn't even loaded.

## Step 4 as built (screens, 2026-11-12)

| iOS | Android |
|---|---|
| Settings → Advanced, last sections: Boarverse switch above Boar Labs | `ExperimentalSection` |
| Settings → Display: the avatar row under Theme (`AvatarPicker`, BOAR's own first) | `AvatarPicker` |
| Settings → Boar Avatars section, teaser in the footer, "Open Boar Avatars" (a sheet on the Mac) | `VaultEntry` in its own section |
| `BoarAvatarsScreen`: count, intro, adaptive grid (150 pt), equipped border, date or Equipped, locked = (18, 18, 24) square with "?" and the clue | `VaultScreen` |
| `FreshAvatarBanner` over every screen (RootView), 6 s, Equip | `FreshTruffle` through `Toasts` (6 s with an action) |
| `Mascot` and `MascotFullView` read `\.truffle` (RootView: `vault.equipped`) | `LocalTruffle`, `TruffleVault.avatar` |
| Reset Settings → `equip(nil)`; Erase All Data → `erase()` (also the equipped avatar) | `SettingsScreen` reset; clear app data |

`TruffleVault.equip` stores `iconId` (Android's key) and only takes unlocked avatars; `equipped` is nil while Boarverse is
off. Names and clues are literals in `AvatarCopy` (generated from Android's EN strings, PT in the catalog). Debug:
`-uiBoarverse YES`, `-uiIcon <id>`, `-uiScreen avatars`; `VAULT='<json>' ICON=<id> scripts/ui-capture.sh` captures with
them. `AvatarsUITests`: Boarverse on, grid, equip Cosmo, the Display row, BOAR's own, Boarverse off.

Differences, on purpose:

- **Clues** that name something iOS doesn't have: PIN → "Lock BOAR.", airplane mode → "no network at all", the APK → the
  App Store, Play Services → "Running without Google Play services." (unlocked at the first open anyway).
- **No mascot in the menu:** the iOS sidebar has none, so the note says "Changes the boar in the chat." and the drawer
  header has no avatar.
- **The banner** sits under the navigation bar (52 pt) over every screen but under sheets and the lock.
- **Extra themes:** come with step 5 (below).
- The Daily Quiz's copy says "Right answers unlock Boar Avatars." again (tile and page).

## Step 5 as built (themes, 2026-11-12)

The palettes aren't re-derived in Swift: `scripts/export-vault-themes.sh` compiles Android's own `ThemeTokens.kt` and
`ExtraThemes.kt` against Compose's `ui-graphics` for the desktop (JetBrains, the 1.9 line of Android's BOM) and prints
every Vault theme's 59 tokens to `Fixtures/golden/theme/vault-themes.json`; `scripts/export-theme-tokens.py` writes
them into `ThemePalettes.swift` (and checks that the JVM's Paper equals the one parsed from the Kotlin source).
`ThemeTokensTests` compares every palette with the fixture. Rerun both after a sync that touches the theme files (needs
`brew install openjdk@17`; Gradle and Compose download on the first run).

Since Android 2.2.0 (adam, Dec 3 and Dec 8) every theme is open to everyone: the picker (Settings menu, setup chips) lists
System and `ThemeTokens.all` (Campfire, Moonlight, Paper, then the six derived ones, Android's order) and `AppModel.theme` is the
stored choice. `starter`, `byAvatar`, `available`, `shown`, `TruffleVault.grantTheme`, the "N more themes" note and the DEBUG
`-uiGrantThemes` launch argument are gone, as Android's `Themes.open`, `starter`, `byAvatar` and `grantTheme` are. Only the
avatars are earned by usage. `Vault.State.themes` stays in the stored JSON (Android's shape) and is no longer written.

## Step 6 as built (app icons, 2026-11-12)

Off by default, as Android's `TRUFFLE_LAUNCHER_ICONS`: `BOAR_LAUNCHER_ICONS = NO` in `App/Config/App.xcconfig` excludes the
icons' catalog and the app ships none. To turn it on:

1. `python3 scripts/build-launcher-icons.py`: one `AppIcon-<id>` set per boar (1024 px PNG) in the git-ignored
   `App/Resources/LauncherIcons.xcassets`, from Android's 512 px art at `SOURCE_SHA`, framed like its adaptive icon
   (the art fills the icon, 288/300 of it visible).
2. `xcodegen generate`.
3. `BOAR_LAUNCHER_ICONS = YES` in `Local.xcconfig` (or on the xcodebuild command line): actool adds every set as an
   alternate icon (`ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS`).

`TruffleVault.launcherIcons` reads `CFBundleAlternateIcons` from the Info.plist, so the code needs no flag of its own.
`applyIcon` puts the equipped avatar on the icon (BOAR's own while Boarverse is off) at Equip, when Boarverse changes and
whenever BOAR becomes active (`onOpen`), which also sets BOAR's own back after a build without the icons. An avatar the
build has no icon for (a stale or half-built catalog) counts as BOAR's own; a call during a switch waits for it and
then checks again. DEBUG `-uiIcon` and `-uiBoarverse` never touch the real icon. The avatar row's note
says "Changes the boar in the chat and the app icon." when the build has them.

- **At once, not when BOAR leaves:** iOS only switches the icon while the app is in front, and always shows its own
  "You have changed the icon" alert. Android switches when the app stops, because disabling the alias it runs from
  closes it.
- **Size:** with the icons the compiled catalog grows from 3 MB to 76 MB (actool keeps every size of each one), which
  is one more reason it stays off.
- **The Mac** never has them: only the Dock icon of a running app could change.
- Checked on the simulator: the Cosmo icon and the system's alert with Cosmo equipped, BOAR's own icon back after
  installing a build without the icons, and `AvatarsUITests` built with the icons (it OKs the system's alert at each
  Equip and logs it: one for Cosmo, one for BOAR's own). Not yet on the iPhone.

## Questions for Android

- `CHATS_100`, `EVAL_SHARED` and `EXPORT` have no avatar; port them anyway (cheap) so the rule table stays identical.
- The unicorn needs `stealth` and `hacker`, which most Android users never get (not de-Googled, not built from source):
  the legendary is effectively for builders only. Fine on Android; on iOS, `stealth` decides whether anyone can get it.
