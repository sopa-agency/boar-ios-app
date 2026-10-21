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
| 2 | System-head warm-up after the model load (`answerPromptPrefix` → `prewarm`, as after titles/summaries) | first-answer prefill 4.47 s (n 2; 4.42–5.14 over 10 runs today) → 4.19 s (4.18–4.20, n 3): saves 187 of 510 tokens but only −0.28 s; the warm-up itself costs 3.9–4.5 s of CPU per launch | 3 + 3 alternating, 90 s apart; nominal → fair (decode ~4 tok/s on both arms late in the batch, decode not compared) | NO: small gain, ~4 s of CPU on every launch even with no question; reverted | — |
| 3 | Persistent ggml thread pool (`llama_attach_threadpool`) instead of one made per `llama_decode` | `BOAR_PPBENCH` (new, prompt speed by size right after load): pool on 512 tok 97.6 / 101.4 tok/s vs off 130.2 / 109.1; 64 tok ≈ 22–24 tok/s on both | 2 + 2 alternating, 30 s apart, nominal → fair | NO: slower; reverted | — |

### Finding for the next round (open)

Prompt speed is not per token: right after a load, 64 tokens run at 22–41 tok/s even when a 512-token batch ran first (pp4: 512 → 97 tok/s, then 64 → 22–41, 256 → 108–115). Small prompts are slow per token on this CPU path (fixed per-call cost of ~2–3 s), which is why prefill of 197, 323 and 510 tokens took 3.9, 4.2 and 4.5 s. Candidates: `n_ubatch` (item 5), flash attention off vs auto, repacked-weight kernels for small batches. The probe: `QA_PP="64,128,256,512" node qa.mjs scenarios.mjs ppbench <tag>`, with `QA_ENV` for the knob.
| 4 | Fixed prefill cost (2026-10-21 afternoon). Probes: flash attention OFF/ON, repack off, BLAS unloaded, Q4_0 / IQ4_NL GGUFs (`BOAR_MODEL_FILE`), llama.cpp b11010 rebuilt for iOS with `-march=armv8.6-a+dotprod+i8mm` | see the finding below; no arm beat the official build on a real prompt | ppbench 2 runs per arm, 30–90 s apart, nominal → serious (hot phone, later on Wi-Fi without the cable) | NO: nothing adopted; the official xcframework and Auto tweaks stay | — |

### Round 4 finding (cause found, no fix adopted)

- **Where the time goes.** A Time Profiler trace of `BOAR_PPBENCH` (`PERF_ENV=... perf.sh record`) shows prompts of ≥ 32 tokens running in `ggml_backend_blas_graph_compute` (Accelerate) with `dequantize_row_q4_K` / `q6_K`: BLAS dequantizes every weight matrix to float on each prompt, a fixed ~2.5–3 s plus ~3 ms per token. Under 32 tokens ggml's CPU kernels run at ~0.1–0.15 s per token.
- **Why.** The official b11010 xcframework's iOS slice is built for plain ARMv8.0: 0 `sdot` / 0 `smmla` instructions (the macOS slice has 153 `sdot`). So the A15's dotprod/i8mm go unused, Q4_K weights are never repacked (load footprint 285 MB in every arm: the weights stay mapped), and BLAS is the fastest path there is. Android loads per-CPU variants (dotprod/i8mm) and pays none of this.
- **Arms.** BLAS unloaded (`ggml_backend_unload`): prompts drop to ~20 tok/s flat, NO. Flash attention OFF: −25 % at 512 tokens; ON = AUTO. Q4_0 / IQ4_NL: within the noise of Q4_K_M (still not repacked on this build). Rebuilt with dotprod+i8mm (`.tools/llama-src`, `IOS_CPU_ARM_ARCH`): repack now happens and costs +1.05 GB footprint (headroom 1.81 → 0.76 GB), load 2.2 → 6.3 s, prompt 27–45 tok/s: NO; with repack off it equals the official build on prompts.
- **Decode not measured cleanly.** From ~16:00 every full answer, on the dotprod build AND on the restored official build, decoded at ~0.3 tok/s (24–31 tokens in 83 s): the phone was off the cable (WDA over Wi-Fi), at thermal fair, possibly in Low Power Mode. Decode comparisons from that window are void; rerun on the cable before judging dotprod's decode.
- **Next.** (a) Decode A/B official vs dotprod (repack off) on the cable, cool phone, 3 runs each. (b) A dotprod build whose repack is limited to what fits (or Q4_0 + repack, 1.1 GB) only for 8 GB devices. (c) Ask upstream/ship our own iOS slice only if (a) shows a real decode gain; a build without dotprod is still needed for A12 (iOS 18 deployment target).
