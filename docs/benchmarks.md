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
  the same directory (moon resolves `ar` next to `cc`). The
  verification runs used the mise conda-gcc `gcc` with
  `/usr/bin/ar` linked alongside it in a scratch directory.
