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

