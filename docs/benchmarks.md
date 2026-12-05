# Benchmarks

Measured 2026-12-05 on the development machine (ThinkPad, Linux
x86-64) with MoonBit 1.0.0-rc1+3c0520448
(`moon 0.1.20261126`, `moonc v1.0.0-rc1+3c0520448`), native
target, via `just bench` (`moon bench --target native`).
Benchmarks are `test (b : @bench.T)` blocks in each package's
test file. Numbers are the reported mean ± σ.

| Benchmark | Mean | Range |
|---|---|---|
| oscillator sine render, 4096 samples | 212.10 µs ± 24.30 µs | 182.21 µs … 253.25 µs |
| white noise render, 4096 samples | 38.24 µs ± 1.89 µs | 35.47 µs … 40.97 µs |
| biquad low-pass `process_block`, 4096 samples | 75.39 µs ± 2.64 µs | 71.42 µs … 80.41 µs |
| FFT, 1024 points | 748.08 µs ± 98.16 µs | 560.90 µs … 861.63 µs |

Notes:

- The FFT is a straightforward iterative radix-2 implementation
  that allocates a twiddle per butterfly; the ~0.75 ms figure is
  a correctness-first baseline, not an optimized result.
- Native builds on this machine need a C compiler and `ar` in
  the same directory (moon resolves `ar` next to `cc`). The runs
  above were made while the only C compiler on the machine was
  the mise conda-gcc, whose bin/ has no plain `ar`, so they used
  that `gcc` with `/usr/bin/ar` linked alongside it in a scratch
  directory. Since 2026-12-05 the machine has a system toolchain
  (build-essential: `/usr/bin/cc`, gcc 15.2, with `/usr/bin/ar`
  alongside it), the conda-gcc was removed from mise, and native
  builds and tests pass with no workaround.

## Update 2026-12-05 (stage 4: FFT optimization)

The FFT now precomputes each stage's twiddle factors once per
stage instead of evaluating cos/sin once per butterfly, and
iterates blocks by stepping instead of a modulo test.

A/B comparison in one session (optimized code vs the previous
implementation restored via `git stash`, same machine, back to
back, `moon bench --target native`):

| FFT, 1024 points | Mean |
|---|---|
| before (per-butterfly twiddles) | 783.21 µs ± 3.28 µs |
| after (per-stage twiddle table) | 413.95–420.27 µs (three runs) |

That is roughly 1.9x faster. All FFT correctness tests
(including the exact phase-rotation test added in the mutation
round) pass unchanged.

Full set, re-measured in the same session as the "after" runs:

| Benchmark | Mean |
|---|---|
| oscillator sine render, 4096 samples | 122.36 µs ± 13.23 µs |
| white noise render, 4096 samples | 14.93 µs ± 0.90 µs |
| biquad low-pass `process_block`, 4096 samples | 77.29 µs ± 0.33 µs |
| FFT, 1024 points | 413.95 µs ± 2.96 µs |

Caution on absolute numbers: across sessions on this machine the
same code has measured anywhere in a ~2x band (the original
table above was recorded under different load). Only the
same-session A/B comparison is meaningful for the optimization
delta; treat absolute figures as order-of-magnitude.

## Update 2026-12-05 (performance tuning, 3 loops)

Three optimization loops, each verified by a same-session A/B
(old code restored with `git stash`) and by the full gate set.
The machine was under variable external load during the
session, so only the A/B ratios are meaningful, not the
absolute numbers.

| Loop | Change | Same-session A/B |
|---|---|---|
| oscillator `render` | specialized loop: phase increment hoisted, output allocated once | 206/177 µs -> 59/58 µs (about 3x) |
| biquad `process_block` | coefficients and state held in locals, output allocated once | 73/74 µs -> 27/30 µs (about 2.5x) |
| FFT 1024 | transform runs on parallel re/im arrays; `ifft` and `magnitude_spectrum` allocate once | 211/323 µs -> 138/128 µs (about 1.9x) |

All three keep the arithmetic identical (same operations in
the same order), so outputs are unchanged; the existing
exact-value tests pass unmodified. A test for `render` with a
non-positive count was added to keep coverage at 100%.

## Update 2026-12-05 (benchmark widening + tuning)

Benchmarks were added for the remaining per-sample and
per-block paths. First measurements this session (the machine
was under heavy external load, so treat the absolute values as
indicative only; tuning decisions used interleaved same-session
A/B runs):

| Benchmark | Mean |
|---|---|
| buffer `apply_gain`, 4096 samples | 14.40 µs |
| buffer `mix`, 4096 samples | 10.42 µs |
| buffer `from_planar`, 2x2048 | 18.75 µs |
| sample `double_to_int16` block, 4096 | 43.79 µs |
| envelope attack+decay, 4096 steps | 14.89 µs |
| ring buffer push/pop, 4096 pairs | 104.79 µs |
| WAV encode, 4096 frames stereo | 76.12 µs |
| WAV decode, 4096 frames stereo | 45.90 µs |

Tuning kept (same-session A/B):

- WAV encode now writes the output by position into a
  once-allocated array, and decode preallocates its samples:
  encode 64/87 µs -> 48/71 µs, decode 45/53 µs -> 32/44 µs
  across two A/B rounds.

Tuning attempted and reverted (no demonstrated gain under the
session's load, so the simpler code stays):

- Buffer operations (`apply_gain`, `clipped`, `mix`, `channel`,
  `from_planar`) rewritten to preallocate: A/B differences were
  inside the noise, with `mix` leaning negative.
- Ring buffer push/pop avoiding `normalize_index` via a
  conditional subtraction: 95 µs vs 96 µs, no measurable change.
- Envelope stage denominators cached as `Double` fields: about
  4%, not worth the extra state.

## Update 2026-12-05 (re-measurement of deferred tuning)

The three tunings deferred earlier in the day (machine under heavy
load) were re-measured in the evening with interleaved same-session
A/B (new code vs old code restored via git stash, moon bench
--target native, per-package runs). Load average was 0.2-0.7
throughout, but the machine still showed bimodal speed states
(a ~2x band, consistent with the powersave governor ramping CPU
frequency): the same code measured e.g. 48 us in one stretch and
~100-110 us in another, and a cold first run after idle could read
~15 us where the warmed value is ~6.5 us. Only paired runs inside
the same speed state were used for decisions; absolute numbers
below are the warmed/fast-state values unless noted.

- Buffer preallocation (apply_gain, clipped, mix, channel,
  from_planar rewritten to allocate once): reverted. Across 9
  runs per variant, old code gave apply_gain 4.92 us (min) /
  ~5.14 us (median), mix 8.47 / 8.56 us, from_planar 7.96 /
  8.01 us; the preallocated version gave 5.42 / 5.83 us, 10.01 /
  12.67 us, 8.48 / 11.05 us. It never beat the old code on any
  of the three benchmarks and was clearly slower and noisier on
  mix and from_planar. The simpler push-based code stays.
- Ring buffer normalize_index avoidance (conditional subtraction
  in push/pop/to_array; normalize_index itself kept):
  adopted (commit 9dc92ac). Paired cycles in the fast state:
  push/pop 4096 pairs 47.68 / 51.53 / 47.65 us (old) ->
  43.72 / 44.93 / 45.65 us (new), about 9% faster; in the slow
  state the same comparison read ~109 us -> ~99 us. The gain is
  consistent in both states and across every paired cycle.
- Envelope denominator caching (attack/decay/release sample
  counts as Double fields): reverted. Warmed fast-state
  values are 6.54 us (old) vs 6.29-6.32 us (new), about 4% --
  the same size as the earlier finding, and not worth the extra
  state. (Cold runs of the old code read ~15 us; that is the
  frequency-ramp artifact, not the code.)

## Tuning round, 2026-12-05 evening (quiet machine)

Reference survey first: mizchi's "Optimizing MoonBit"
(moonbitlang.com pearls) tunes by cutting allocations and
per-element overhead in hot paths, always measured. Applied
that lens to the remaining hot spots here.

- FFT family refactor: adopted. `fft`, `ifft` and
  `magnitude_spectrum` now share one private `transform` over
  parallel re/im arrays. `ifft` fuses its conjugations into the
  unpack / repack passes instead of building two intermediate
  `Array[Complex]` values, and `magnitude_spectrum` feeds the
  transform directly from the real samples instead of
  materializing an `Array[Complex]` first. The arithmetic (and
  its order) is unchanged; new benches for `ifft` and
  `magnitude_spectrum` at n = 1024 were added to see this.
  Interleaved A/B (git stash), same session: fft 102.14 ->
  53.79 us, ifft 176.64 -> 62.35 us, magnitude_spectrum
  123.96 -> 49.41 us.
- WAV encode/decode inlining (inline `read_i16le` /
  `int16_to_double` in the decode loop, inline
  `write_u16le_at` in the encode loop, hoist the samples
  array): reverted. Across three interleaved A/B pairs the
  inlined encode never beat the original (50.45 / 51.18 /
  32.56 us new vs 45.73 / 31.16 / 29.80 us old) and decode was
  a wash (23.09 / 34.56 / 19.94 new vs 34.56 / 20.38 / 18.34
  old). The compiler already inlines these one-line helpers;
  the original code, which reuses the named conversions,
  stays.

- FFT twiddle table: adopted. `transform` now builds one
  twiddle table for the largest stage and indexes it with a
  per-stage stride (`k * (n / size)`), so the transform makes
  no trig calls and allocates two arrays once instead of two
  per stage. Table entries use the largest stage's angle
  formula, so twiddles for smaller stages can differ from the
  previous per-stage computation by about 1 ulp; the FFT
  tests' tolerances (1e-9) absorb this, and all exact-value
  tests still pass. Judged by run minima (the governor flipped
  speed states mid-sequence several times, contaminating some
  means): fft min 53-56 -> 44.8 us, ifft min ~55 -> 45.2 us,
  magnitude_spectrum min ~43 -> 37.9 us at n = 1024.

## wasm-gc baselines and FFT storage variants, 2026-12-05 night

First wasm-gc measurements (`moon bench --target wasm-gc`).
Most packages sit at roughly 1-3x their native times; the
outlier is oscillator sine render at 265 us vs ~59 us native
for 4096 samples, which is the platform cost of `sin` on
wasm-gc, not code shape (white noise render is 24 us).

FFT internal storage, three variants at n = 1024
(native / wasm-gc, fft / ifft / magnitude_spectrum):

- Array with checked access (previous): 45 / 46 / 39 us
  native, 157 / 153 / 120 us wasm-gc.
- FixedArray + unsafe access: 86 / 74 / 34 us native,
  99 / 83 / 90 us wasm-gc. Fastest on wasm-gc, but the
  native fft/ifft regress about 2x.
- Array + unsafe access: 41 / 41 / 33 us native,
  113 / 114 / 97 us wasm-gc. Faster than checked access on
  both targets and fastest on native.

Adopted: Array + unsafe access, confined to the fft package
internals, where every index is in range by loop
construction. The public API still validates lengths and
raises as before.

## Batch-2 hot paths, 2026-12-05 night (native)

New benches were added for the batch-2 paths that had none
(fir direct convolve, filter Svf/OnePoleLowpass/DcBlocker
process_block, dynamics LevelDetector process_block, wav
float32/pcm24 decode, buffer crossfade/mid_side/normalize).
All judgements are interleaved same-session A/B pairs (git
stash), comparing run minima, because the machine's speed
state swings about 2x between runs.

Adopted (identical arithmetic unless noted):

- filter: `Svf::process_block`, `OnePoleLowpass::process_block`
  and `DcBlocker::process_block` were specialized like
  `Biquad::process_block` (coefficients/state in locals, no
  per-sample call or, for Svf, no per-sample `SvfOutput`):
  svf 4096 min 55.7 -> 32.6 us, onepole 25.0 -> 13.1 us,
  dcblocker 35.4 -> 10.8 us.
- dynamics: `LevelDetector::process_block` updates the state
  in a specialized loop and computes `level()` once at the
  end instead of per sample (Rms mode also skips a `sqrt`
  per sample): peak min ~27 -> 15.8 us, rms ~27 -> 15.9 us
  at 4096 samples.
- buffer: `crossfade` restructured into region-wise loops
  (head copy / overlap / tail copy) with the fade gains
  evaluated once per frame instead of per channel and no
  per-sample `frames()` division: min 69.8 -> 31.9 us for
  two 4096-frame buffers with a 1024-frame overlap.
  `mid_side` and `normalize` were measured and left as-is.
- fft: `fft_real` now packs even/odd samples into
  bit-reversed parallel arrays and runs the shared
  `transform` directly, instead of building a packed
  `Array[Complex]`, calling `fft` and unpacking again:
  min 51.2 -> 35.8 us at n = 1024. Bluestein's `chirp`
  factors are evaluated once into a table instead of three
  times (pure function of (n, j), identical values):
  `dft` at n = 999 min 438 -> 362 us.
- fir: `convolve_fft` uses `fft_real` for both real inputs
  (min 1.38 -> 1.21 ms for 4096 x 255). This is the one
  adopted change that alters numerics, at floating-point
  round-off level only, which is the function's documented
  contract. Direct `convolve` uses `unsafe_get`/`unsafe_set`
  in its scatter loop (indices in range by construction,
  same accumulation order): min 1.03 ms -> 0.71 ms.
- resample: the kernel weights depend only on the phase of
  the output position, and with integer rates there are
  only `to_rate / gcd` distinct phases, so the weights are
  tabulated once per phase instead of evaluating sin/cos
  for every tap of every output: 4096 samples 44100 ->
  48000, min 4.86 ms -> 0.33-0.72 ms. Numeric caveat: `d`
  is computed from the decomposed position, so kernel
  arguments can differ from the direct evaluation by about
  1 ulp (and a boundary tap whose window weight is ~0 can
  flip in or out); the per-output weight normalisation
  absorbs this, and a constant signal still comes out
  exactly constant. Rates with too many phases fall back
  to the direct loop.
- wav: `decode` dispatches on the sample format once,
  with one specialized loop per format (each body is the
  former `decode_sample` branch verbatim): float32 decode
  min 31.7 -> 23.9 us, pcm24 21.5 -> 19.2 us, pcm16
  21.4 -> 16.3 us at 4096 frames stereo.

Tried and reverted:

- resample: `unsafe_get` for the input sample alone
  (without the phase table) showed no measurable gain --
  the trig evaluations dominate -- so it only survives
  inside the adopted phase-table/fallback loops, where it
  is free.

wasm-gc figures for the same benches (single run each):
resample 735 us (the phase table removes the trig cost
that dominates this path on wasm-gc too), convolve 893 us,
convolve_fft 2.01 ms, fft_real 52 us, dft 999 424 us,
svf 35.6 us, onepole 16.5 us, dcblocker 14.3 us,
crossfade 133 us, mid_side 41.8 us.
