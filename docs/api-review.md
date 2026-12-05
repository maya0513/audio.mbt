# Public API review

Date: 2026-12-05, after the stage-2 additions (wav, midi,
degree-spelled generation). The libraries are unpublished, so
breaking changes were allowed in this pass; each one is listed
below with its reason. No semantics changed anywhere else.

## Changes made

### audio

- `BufferError` gained a variant `InvalidFrames(Int32)`, and
  `AudioBuffer::silence` now raises it for a negative frame
  count. It previously raised `LengthNotMultiple`, which
  describes a different failure (a sample array whose length is
  not a whole number of frames) and sent callers debugging in
  the wrong place.

## Reviewed and kept, with reasons

- Proof entry points are public on purpose: `clamp_int16`
  (sample), `normalize_index` (ringbuffer). They are the proven
  cores other code builds on, and `moon prove` contracts are
  part of their interface.
- Stateful types (`Oscillator`, `Envelope`, `Biquad`,
  `RingBuffer`, `NoiseGenerator`) are `pub struct` with private
  fields; value types that are safe to construct freely
  (`AudioBuffer`, `Adsr`, `BiquadCoeffs`, `Complex`) are
  `pub(all)`. This split is consistent across packages.
- Free functions in `sample` / `window` / `fft` / `wav` versus
  methods on the stateful types follows the dasp-style
  Sample / Frame / Signal separation the library started from.
- `wav` uses `encode` / `decode` because the package has no
  other codec primitives to collide with (contrast with the
  music library's midi package, below).
- Every public item carries a docstring; the generated
  `pkg.generated.mbti` files were read in full for this review.

## Update 2026-12-05 (API shape pass)

A later pass reversed two positions recorded above:

- `AudioBuffer` is no longer `pub(all)`: it is now a
  `pub struct` with read-only fields, because its constructor
  validates invariants (positive channel count and sample
  rate, a whole number of frames) that free field mutation
  could bypass. `Adsr`, `BiquadCoeffs` and `Complex` remain
  `pub(all)`; they carry no cross-field invariants.
- Same-type argument clusters in constructors and design
  functions are now labeled arguments: `AudioBuffer::new`,
  `AudioBuffer::silence`, `from_planar`, `Adsr::new`,
  `lowpass_coeffs` / `highpass_coeffs` (whose first parameter
  is renamed `frequency` -> `cutoff`), `Oscillator::new` and
  `window_value`.
