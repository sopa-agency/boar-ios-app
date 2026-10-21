# Perf loop — one resource cost per round (iPhone 13)

TL;DR: each round picks ONE item below, measures it on r4to's iPhone 13 (4 GB, iOS 26.6, USB) with ≥ 2 runs per side, changes one thing, and keeps it only if the gain beats the noise and nothing else gets worse (TTFT, tok/s, peak footprint/headroom, hangs, answer quality). The loop stops after 3 rounds in a row with nothing over the noise, or when the backlog is empty.

```bash
S=~/.claude/skills/iphone-app-qa; B=$S/examples/boar/scenarios.mjs
node $S/scripts/qa.mjs $B perf <tag>                        # TTFT, prefill, decode tok/s, peak footprint, stalls
QA_ENV='{"BOAR_THREADS":"2/4"}' node $S/scripts/qa.mjs $B perf <tag>   # same with launch env (see scenarios.mjs)
bash scripts/perf.sh record <name> 30 && bash scripts/perf.sh report <name>   # cold launch, hangs
```

Baseline (2026-10-21, Release, Qwen3-1.7B Q4_K_M, CPU, 2 threads, ctx 2048): cold launch → first frame ~0.8 s; model.load 1.1–2.2 s (22 → 289 MB); TTFT ~5.0 s for the greenhouse question (prefill 4.46 s for 510 tokens = 114 tok/s); decode 10.4–12.5 tok/s; peak footprint ~415 MB, headroom ~1.68 GB.

## Backlog (objective number per item)

| # | Item | Number to move | Why it may pay |
|---|---|---|---|
| 1 | Prompt threads (`threadsBatch`): Auto = 2 (the 2 P cores of the A15); try 4 / 6 (adds E cores) | prefill ms for 510 tokens; TTFT | prefill is compute-bound, decode is memory-bound; the 4 E cores sit idle during prefill |
| 2 | Decode threads: 2 vs 3 | decode tok/s | E cores may add bandwidth or only add sync cost |
| 3 | Prompt size (system prompt + retrieved context ≈ 510 tokens for a plain question) | prompt tokens; TTFT | every token costs ~9 ms of prefill |
| 4 | Prefix KV reuse across answers (system prompt prefix kept in the cache) | prefill ms on the 2nd question of a session | `510 decoded` of 510: the shared prefix is recomputed each answer |
| 5 | `n_batch`/`n_ubatch` 512 vs 256 for prefill on the CPU | prefill ms; peak footprint | smaller compute buffer, maybe better cache locality |
| 6 | Context size 2048 vs KV memory (f16 KV ≈ 112 MB at 2048 for Qwen3-1.7B) | footprint after load; headroom | q8_0 KV halves it if quality holds |
| 7 | Embedder load at first question (72 ms) and its footprint | embedder.load ms; TTFT of 1st answer | small; check it is not on the critical path |
| 8 | Idle CPU with nothing happening (RevealPacer ticks, PerfMonitor watchdog ping) | idle CPU % over 30 s | timers wake the CPU when the app is idle |
| 9 | Memory after answers (5 questions in one launch) | footprint after each answer | leaks or growing caches |
| 10 | Model load: repack (1.1–2.2 s, 22 → 289 MB) vs mmap-only | model.load ms; footprint | repack doubles prefill speed, so likely keep; record the trade |
| 11 | Energy when backgrounded mid-answer | CPU after backgrounding | generation should keep or pause by design; no busy timers |

## Rounds

| Round | Item | Before → after | Runs (thermal, spacing) | Verdict | Commit |
|---|---|---|---|---|---|
| 1 | Prompt threads 2/2 → 2/4 (`BOAR_THREADS`) | prefill 510 tok 4.56 s (4.42–5.14, n 8) → 3.95 s (3.89–3.99, n 7), TTFT −0.55 s; **but decode 5.4–6.5 tok/s in 5 of 8 runs (one timed out at 85 s) vs 9.0–11.5 in 8 of 8 at 2/2**; 2/6 prefill 4.06–4.28 s | 8 + 8 (+2 at 2/6), alternating, both orders, 45–90 s apart, thermal not logged yet | NO: the decode loss costs more than the prefill gain; Auto stays 2/2. Kept `BOAR_THREADS=<decode>/<prompt>` as an A/B knob and the thermal state on every perf line | (this commit) |
