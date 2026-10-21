# Release QA (2026-10-21, target 2026-10-25)

TL;DR: a 7-dimension review (Workflow, 4 Opus finders → 4 Opus refuters, every finding refuted once) confirmed 18 findings in 12 bugs. All 12 are fixed, with unit tests where the engine changed. On the iPhone 13 the fast harness (`../.tools/appium/qa/`, outside this repo, one scenario in 8–20 s, no full answer unless it measures one) reproduced #2 on the old build and passes it on the new one. No performance regression. Performance before and after is at the end.

```bash
node ../.tools/appium/qa/qa.mjs stop-search <tag>      # one scenario, seconds, no full answer (see that README)
BOAR_DEVICE=<udid> bash scripts/perf.sh record <name> 35   # cold launch trace (Release)
```

## Ledger

Fix commits: #1–#6 `2ea4e9d` (chat), #7–#10 `d887c47` (lock), #11–#12 `330a488` (data); no auto-keyboard at launch: see the commit after `d33801c`. Built from `9f54d9b`.

| # | Bug (review ids) | Repro | Fix | Verified |
|---|---|---|---|---|
| 1 | Stop before the first word is lost: during the search or "Loading the model…" the whole answer streams under "Stopping…", is marked Stopped, and the new chat keeps no title (chat-answer-1, concurrency-1/2, models-platform-remote-1) | device: `stop-search`, `stop-load` | `AnswerRequest.shouldStop` read after the search and on each piece; the chat checks Stop after the model load and re-cancels on a piece that arrives after Stop; stopped empty answers are not saved | unit (`aStopDuringTheSearch…`); device: no regression, both PASS on old and new builds. The window before generation (≈0.4 s of search, or a load still running) is shorter than the automation link's tap latency (0.6–1.5 s), so the old build couldn't be made to fail there |
| 2 | Picking another chat while an answer streams is ignored: the sidebar shows B, the screen keeps A, the next question lands in A (concurrency-5, chat-answer-6) | device: `switch-chat` | the answer keeps streaming into its own chat while another chat (or a new one) is open, and is live again when its chat is reopened; asking elsewhere meanwhile says "BOAR is still answering in another chat" (one model). The first fix stopped the answer on a switch; r4to didn't want that | device: `switch-chat` FAIL on 9f54d9b (the picked chat showed the running answer and its Stop button); PASS now (picked chat clean, the answer not ended by the switch, live with its Stop button on return) |
| 3 | Try Again: a failed answer that had text stayed in the database (duplicate on reopen); on an older failed answer the new one appended at the bottom with later turns as history (chat-answer-3) | code (needs a dropped remote stream) | Try Again only on the last answer; the old row is deleted from the store first | unit + code |
| 4 | End reasons ignored: a full context ("decode failed") cut the answer silently; an empty answer showed a blank row with no Try Again (chat-answer-5) | code | "The answer ran out of room and was cut short" note; an empty, non-stopped answer is a failure with Try Again | code |
| 5 | Backgrounding while the title or summary is written saved "New chat" or an empty summary (concurrency-3) | code | Stop also cancels the background title/summary task, whose save checks `Task.isCancelled` | code |
| 6 | An engine setting or model change mid-answer cut it short and it was saved as complete (concurrency-4) | code | stopReason "cancelled" without Stop marks the answer Stopped | code |
| 7 | With the lock on, sheets (source passage, tones, receipt) stayed above the lock screen and in the app-switcher snapshot (data-security-1) | device needs Face ID / passcode (not automated) | sheets close, without animation, as soon as the chats are shielded (`LockShield.swift`) | build |
| 8 | At a locked cold launch the composer got focus behind the lock: Return sent and wrote plaintext rows (data-security-2) | device needs the lock on | content under the lock is disabled and hidden from VoiceOver; focus waits for unlock | build |
| 9 | Turning the lock on/off raced in-flight writes: rows sealed with a deleted key or left plain (data-security-3) | timing race | `ChatStore.switchCipher` reseals and swaps under the store's lock; every seal/open runs under it | unit |
| 10 | Turning the lock on left chat titles in Spotlight until a relaunch (data-security-4) | code | `AppLock.onLockChanged` reloads the sessions (Spotlight sync) | code |
| 11 | A document import killed midway left an active collection claiming its full passage count (data-security-5) | code | the collection is created off and turned on after its last passage; launch removes unfinished ones | unit |
| 12 | Downloads: two callers of the same asset (Models + setup) overwrote each other's continuation; the first hung forever (data-security-6). Partial GGUFs counted as installed (models-platform-remote-3). Mac on Your Network: the address was saved only on Return; `https://host` was forced to :8080 (models-platform-remote-4/5) | code | waiters list per transfer; installed = full size on disk; save on disappear; https keeps 443 | unit (parse) + code |

Streaming feel (r4to, 2026-10-21): the answer grew a token at a time (5 characters per update, up to 14, 11.5 updates/s). `RevealPacer` shows a share of what arrived every ~33 ms: 27.6 updates/s, 2 characters per update (max 4), trailing the model by ~0.1 s; main thread 2 % while streaming; decode unchanged within noise (10.4–12.5 tok/s with it, 11.5 without). `BOAR_REVEAL=0` turns it off for A/B. A 30 fps XCTest screen recording can't judge it on the iPhone 13: the recorder starves the model (3 words in 9 s).

Rejected by the refuters (not bugs as written): answer text saved only at the end (chat-answer-2), per-token markdown re-parse on the main thread (chat-answer-4: no `main.stall` during a 355-token answer on the device), 4B labelled "May be slow" (models-platform-remote-2), background-session handler wait (data-security-7).

Setup flow (`App/Features/Setup/*`, `SetupFlow.swift`): no confirmed bug there; nothing changed.

## Performance (Release, iPhone 13, Qwen3-1.7B Q4_K_M on CPU)

| Metric | Before (9f54d9b) | After |
|---|---|---|
| Cold launch → first frame | 0.99 s | 0.80 s |
| Microhangs at launch | 1 × 277–365 ms on every launch (keyboard opening with the home) | none on 2 of 3 launches once the home stopped opening the keyboard; 325 ms on the first launch after install (cold caches) |
| model.load | 1.5–2.1 s, 22 → 289 MB | 1.1–1.9 s, 23 → 289 MB |
| TTFT ("greenhouse effect in detail", 3 sources) | 4.8–5.0 s (prefill 4.4–4.6 s) | 5.0–5.1 s (prefill 4.6–4.7 s) |
| Decode | 10.8–11.1 tok/s | 11.2 tok/s (9.0 on a back-to-back second run: thermal) |
| Peak footprint while answering | 414–416 MB (headroom 1.68 GB) | 405–419 MB |
| main.stall during the answer | none | none |

No change here touches decoding or loading; the differences are run-to-run noise (1–2 runs per build, phone charging, back-to-back runs heat it). The launch microhang came from the keyboard opening with the home; r4to chose to drop the auto-focus.

## Tooling changes

- `scripts/perf.sh record`: Xcode 27's xctrace can't attach to an app launched suspended ("Cannot find process") and an all-process recording takes minutes to save, so it records with `--launch`; launch marks still reach the trace. `perf_report.py` adds the app lifecycle (time to first frame) and keeps only BOAR's rows.
- The WDA runner's signing identity had expired; it was rebuilt and signed on this MacBook (bundle team.sopa.boar.wda).
- Fast device harness `../.tools/appium/qa/` (`qa.mjs smoke|stop-search|stop-load|switch-chat|perf`): one Appium session per scenario, the app console parsed live, inference stopped as soon as the check is decided.

## Open

- Model-written chat titles can come out clipped at the start ("n how the greenhouse effect works in detail", seen in the sidebar on the device): not investigated.
- Lock-screen fixes (#7, #8) are checked by build and code only: testing them needs Face ID / the passcode on the phone.
