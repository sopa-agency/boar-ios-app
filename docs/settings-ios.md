# Settings on iOS (Android 2.1.0, BOAR-81)

Android leads. Android 2.1.0 retired the profiles (Starter, Explorer, Pro, ported in BOAR-52) and made Settings one simple page
for everyone. This is what the iOS port does differently.

## What is ported

- **Profiles retired** (`AppSettings.retireProfiles`, run once in `BoarServices.init` before anything reads a setting): below Pro
  the seven paused Pro values are cleared; on Pro, or on an install from before profiles, they stay and technical details are
  written on if nothing was stored. A fresh install starts with technical details off. The stored profile and its update note go.
  No getter is gated by a profile any more.
- **Settings, in Android's order**: the custom chat setup line ("Chat setup: custom, from Evaluation", Reset to Auto) when the
  engine setup isn't Auto; Display & Theme (theme, Boar Avatar strip, haptics, live speed); Answers (Read more
  sources, on a phone that qualifies); Language & Voice; Chats; Privacy; Plugins (builds with plugins); Start Over; About.
- **Gone from Settings**: the profile pills and update note, How BOAR answers (the chat's style sheet has the styles and Deep
  Research), Experimental. Setup has no Plugins page.
- **About** and the guide no longer name a profile, Advanced tweaks or Experimental. About has a folded This iPhone section
  with Advanced's iPhone & Storage rows (not in BOAR Simple, nor in the Mac's About window).
- **Boarverse is on**, its switch hidden (`TruffleVault.switchShown`, Nov 28): on in builds with plugins; shown again, the saved
  choice counts, on by default. BOAR Simple has no Boarverse. The avatar row shows ten avatars and All, scrolling sideways.
- **One row pattern** (`SettingsActionRow`): a title, a short note under it and a small button on the right, for Chat History,
  the speech engine and Start Over.
- **One type scale** (`TypeScale`): Standard sizes, body 16, subtext 14, caption 12, micro 11. iOS shows Standard and lets
  Dynamic Type scale it.

## Deliberate differences

- **Advanced stays, until Device setup**: Android moved the builders' rows to Evaluation › Device setup (Model Catalog). iOS has
  no Device setup yet, so they stay under Settings › Advanced, grouped as Device setup groups them: Engine (the answer engine,
  Engine Tweaks, Benchmark), Answering (answer length, adaptive routing, staged quotes, recent turns kept), Memory (free memory and
  after how long) and Diagnostics (technical details, iPhone & Storage). The debug log stays under Engine Tweaks. The custom setup
  line and the guide already say "Evaluation", as Android's do. About's "Measure your own iPhone" says Settings, Advanced, Benchmark.
- **No language, text size or orientation row**: iOS sets the language per app in the system Settings (Language & Voice says so),
  Dynamic Type replaces the text size, and the app rotates with the system.
- **No CPU build**: iOS ships one llama.cpp build, so Reset to Auto has no "applies after a restart" toast.
- **Lock, not PIN**: Privacy locks with Face ID, Touch ID or the passcode.
- **Confirm chat delete** ("Ask Before Deleting a Chat") stays in Chats (Android has Undo instead).
- **No unreadable settings file**: the iOS stores never report one, so Android's `loadFailed` case is not ported.
- **The Mac's Settings window** has the same sections as tabs: General, Privacy, Plugins, Advanced, Storage and Engine.
