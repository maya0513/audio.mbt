# Changelog

All notable changes to `maya0513/audio` are recorded here.
The format follows Keep a Changelog, and the project uses
semantic versioning.

## [Unreleased]

### Changed

- Breaking: same-type constructor and design-function
  arguments are now labeled. `AudioBuffer::new` (`channels~`,
  `sample_rate~`), `AudioBuffer::silence` (`channels~`,
  `frames~`, `sample_rate~`), `from_planar` (`sample_rate~`),
  `Adsr::new` (`attack_samples~`, `decay_samples~`,
  `sustain_level~`, `release_samples~`), `lowpass_coeffs` /
  `highpass_coeffs` (`cutoff~`, `sample_rate~`, `q~`; the
  first parameter was previously named `frequency`),
  `Oscillator::new` (`frequency~`, `sample_rate~`) and
  `window_value` (`length~`, `index~`).
- Breaking: `AudioBuffer` is now a `pub struct` with
  read-only fields instead of `pub(all)`, so the invariants
  validated by `AudioBuffer::new` cannot be bypassed by field
  mutation.

## [0.1.0] - 2026-12-05

First complete local version. Not published.

### Added

- `sample`: unit-sample conversions with saturation, dB <-> gain.
- `buffer`: interleaved `AudioBuffer` with planar conversion,
  gain, mix, clip, peak / RMS.
- `oscillator`: phase-accumulator waveforms (sine / square /
  sawtooth / triangle) and deterministic LCG white noise.
- `envelope`: ADSR envelope as a sample-stepped state machine.
- `filter`: RBJ Audio EQ Cookbook biquads (low-pass / high-pass),
  Direct Form I.
- `ringbuffer`: fixed-capacity ring buffer.
- `window`: rectangular / Hann / Hamming windows.
- `fft`: radix-2 FFT / IFFT and magnitude spectrum; twiddle
  factors precomputed per stage.
- `wav`: in-memory WAV codec on `Bytes` (16-bit PCM encode /
  decode, chunk skipping, header validation).
- Quality gates: tests on all four targets, 100% test coverage,
  `moon prove` goals in `sample` and `ringbuffer`, mutation
  testing at 100% (see `docs/mutation-testing.md`).
