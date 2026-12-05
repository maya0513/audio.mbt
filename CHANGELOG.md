# Changelog

All notable changes to `maya0513/audio` are recorded here.
The format follows Keep a Changelog, and the project uses
semantic versioning.

## [Unreleased]

## [0.2.0] - 2026-12-05

### Added

- `filter`: the rest of the RBJ family (`bandpass_peak_coeffs`,
  `bandpass_skirt_coeffs`, `notch_coeffs`, `allpass_coeffs`,
  `peaking_coeffs`, `lowshelf_coeffs`, `highshelf_coeffs`),
  the Zavalishin trapezoidal `Svf` (simultaneous low / band /
  high outputs), `OnePoleLowpass` and `DcBlocker`.
- `window`: Blackman, Blackman-Harris, Kaiser (series Bessel
  I0), FlatTop, Bartlett and Welch window kinds.
- `fft`: `fft_real` (even/odd packing), arbitrary-length
  `dft` (Bluestein), `dct2` / `dct3`, and `goertzel` single-bin
  analysis. `FftError` gains `InvalidBin`.
- New package `fir`: windowed-sinc low-pass / high-pass
  design, direct `convolve` and FFT-based `convolve_fft`.
- New package `resample`: windowed-sinc resampling between
  two rates given as parameters.
- New package `dynamics`: peak / RMS `LevelDetector` with
  attack/release smoothing and the static soft-knee
  `gain_reduction_db` curve. No presets, makeup gain or
  side-chaining.
- `sample`: deterministic TPDF `Ditherer` (explicit seed) for
  int16 / int32 quantisation.
- `envelope`: `trigger_from_current` on all envelopes, plus
  AR (`Ar` / `ArEnvelope`) and ASR (`Asr` / `AsrEnvelope`)
  parameter types and state machines.
- `oscillator`: polyBLEP correction for square and sawtooth
  in `Oscillator`, pink (Paul Kellet) and brown noise on
  `NoiseGenerator`, and `TableOscillator` over caller-supplied
  tables. `OscillatorError` gains `EmptyTable`.
- `buffer`: `normalize` (explicit peak target), `fade_in` /
  `fade_out` (linear and equal-power), silence detection and
  `trim_silence`, `crossfade`, `mid_side` / `from_mid_side`
  and `reverse`. `BufferError` gains `InvalidPeakTarget` and
  `InvalidThreshold`.
- New package `analysis`: autocorrelation, zero-crossing
  rate, spectral centroid and spectral flatness (numeric
  outputs only).
- `wav`: `decode` now accepts PCM 8/24/32-bit and float32 in
  addition to PCM16; `encode_format` writes any of them via
  the new `SampleFormat` enum; `decode_smpl` / `encode_smpl`
  handle the `smpl` chunk as raw numeric metadata
  (`SmplMetadata` / `SmplLoop`) separate from `AudioBuffer`.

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
- `Adsr` is now a `pub struct` with read-only fields, like
  `AudioBuffer`.
- `wav`: format tag 3 (float) and 8-bit PCM no longer raise
  `UnsupportedFormat` / `UnsupportedBits` from `decode`; they
  are supported (see Added). Format 6 and 12-bit PCM remain
  unsupported examples in the tests.

### Performance

- Hot paths tuned with interleaved A/B benchmarks (see
  `docs/benchmarks.md`): `resample` evaluates its kernel
  weights once per phase, `convolve_fft` uses the real FFT,
  `fft_real` runs the shared transform directly, the
  `process_block` loops of `Svf` / `OnePoleLowpass` /
  `DcBlocker` / `LevelDetector` are specialized, `crossfade`
  is region-wise, and wav `decode` dispatches per sample
  format once instead of per sample.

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
