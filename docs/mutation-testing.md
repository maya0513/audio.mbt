# Mutation testing

Date: 2026-12-05. Toolchain: MoonBit 1.0.0-rc1+3c0520448, native
target (`moon test --target native`).

## Method

There is no standard mutation-testing tool for MoonBit, so the
mutations were applied by a throwaway script (kept outside this
repository) that, for each mutant: copied the repository to a
temporary directory, applied exactly one source-level replacement
(operator change, boundary off-by-one, sign flip, constant change),
and ran the full test suite on the copy. A mutant is "killed" when
the suite fails on the copy. The baseline (unmutated copy) passes.
No mutant was ever applied to this repository itself.

## Results

- Mutants introduced: 35
- Killed by the original suite: 26
- Survived the original suite: 9 — each survivor was then killed by
  a new test added to this repository (re-run: 9/9 killed)
- Final mutation score: 35/35 (100%)

## Survivors and the tests that kill them

| Mutant | Change | New test |
|---|---|---|
| A11 | `AudioBuffer::silence` rejects 0 frames (`< 0` → `<= 0`) | "silence with zero frames is a valid empty buffer" |
| A12 | Square wave boundary at phase 0.5 (`<` → `<=`) | "square wave at exactly half phase is low" |
| A16 | Noise LCG multiplier 1664525 → 1664526 | "noise generator exact sequence for seed 42" (exact first sample, hand-computed LCG state) |
| A17 | Noise seed-0 remap constant 0x9E3779B9 → ...B8 | "noise generator seed zero uses the remapped constant" |
| A20 | ADSR release ramp direction (`release_from * (1 - t)` → `* t`) | "release ramp descends linearly from the release level" (exact 0.6/0.4/0.2/0.0 steps) |
| A21 | Sustain level 1.0 rejected (`> 1.0` → `>= 1.0`) | "sustain level boundaries 0 and 1 are accepted" |
| A23 | Low-pass alpha factor (`/(2q)` → `/q`) | "lowpass and highpass coefficients exact values at q 1" (hand-computed RBJ coefficients) |
| A24 | Biquad `b1` tap reads x[n-2] instead of x[n-1] | "biquad process uses the previous input sample for b1" (hand-computed outputs) |
| A29 | FFT twiddle angle sign flipped | "fft of a shifted impulse has the exact phase rotation" (bin values, not just magnitudes) |

The recurring lesson: property-style tests (DC gain, roundtrips,
magnitude spectra, determinism) are blind to sign, direction and
constant errors. Exact-value tests at boundaries and on individual
outputs are what kill those mutants.
