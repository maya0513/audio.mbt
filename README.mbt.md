# maya0513/audio

Foundational audio DSP library for a DAW, written in pure MoonBit.
In-memory only: no FFI, no file IO, no async, so every package
builds and tests on all targets (wasm, wasm-gc, js, native).

Internal sample representation is `Double` (`Array[Double]`),
following the Sample / Frame / Signal separation of Rust's dasp
and the API surface of the pure-MoonBit `moonbit-dsp` package.

**Status: not published.** This repository is local-only for now;
it is not on GitHub or mooncakes.io.

## Scope and non-goals

In scope: unit-sample conversion, in-memory buffers, signal
generation (oscillators, noise), envelopes, biquad filters, ring
buffers, window functions, FFT, and an in-memory WAV (PCM16)
codec. Everything is a pure function over in-memory data.

Out of scope, by design:

- Audio devices, realtime streaming and file IO. This library
  never touches the outside world; hosts move bytes and samples
  across the boundary.
- DAW-level concerns: tracks, clips, sequencing, mixing desks,
  effect chains and plug-in hosting belong to libraries built
  on top of this one, not in it.
- Sample-rate conversion, FIR filter design and spectral
  processing beyond the FFT itself are added only when the DAW
  built on this library actually needs them.
- Music theory. Pitch, scales and chords live in
  `maya0513/music`; this library only receives frequencies as
  `Double` hertz values and never imports it.

## Scope and non-goals

In scope: unit-sample conversion, in-memory buffers, signal
generation (oscillators, noise), envelopes, biquad filters, ring
buffers, window functions, FFT, and an in-memory WAV (PCM16)
codec. Everything is a pure function over in-memory data.

Out of scope, by design:

- Audio devices, realtime streaming and file IO. This library
  never touches the outside world; hosts move bytes and samples
  across the boundary.
- DAW-level concerns: tracks, clips, sequencing, mixing desks,
  effect chains and plug-in hosting belong to libraries built
  on top of this one, not in it.
- Sample-rate conversion, FIR filter design and spectral
  processing beyond the FFT itself are added only when the DAW
  built on this library actually needs them.
- Music theory. Pitch, scales and chords live in
  `maya0513/music`; this library only receives frequencies as
  `Double` hertz values and never imports it.

## Packages

| Package | Contents |
|---|---|
| `maya0513/audio/src/sample` | Unit-sample conversions (Double <-> Int16/Int32/Float) with saturation, dB <-> linear gain. `clamp_int16` is proven. |
| `maya0513/audio/src/buffer` | Interleaved `AudioBuffer`: planar conversion, gain, mix, clip, peak / RMS. |
| `maya0513/audio/src/oscillator` | Phase-accumulator oscillator (sine / square / sawtooth / triangle) and a deterministic LCG white-noise generator. |
| `maya0513/audio/src/envelope` | ADSR envelope as a sample-stepped state machine. |
| `maya0513/audio/src/filter` | RBJ Audio EQ Cookbook biquads (low-pass / high-pass), Direct Form I processing. |
| `maya0513/audio/src/ringbuffer` | Fixed-capacity ring buffer. `normalize_index` is proven. |
| `maya0513/audio/src/window` | Rectangular / Hann / Hamming windows. |
| `maya0513/audio/src/fft` | Radix-2 FFT / IFFT over a `Complex` type, magnitude spectrum. Floating-point DSP is covered by tolerance tests, not proofs. |
| `maya0513/audio/src/wav` | In-memory WAV codec on `Bytes`: 16-bit PCM encode / decode (chunk skipping, header validation, roundtrip-tested). Float WAV and other bit depths are rejected explicitly. No file IO. |

## Example

```moonbit
let osc = @oscillator.Oscillator::new(@oscillator.Waveform::Sine, 440.0, 48000)
let samples = osc.render(4800) // 0.1 s of A4
```

## Development

The toolchain is pinned with mise (`mise.toml`): MoonBit
1.0.0-rc1 via `vfox:maya0513/vfox-moonbit`, plus Z3 for
`moon prove`. All day-to-day commands are in the `justfile`:

```sh
just check     # moon check --deny-warn --target all
just test      # moon test on native, wasm, wasm-gc and js
just coverage  # must report no uncovered lines
just prove     # moon prove for the proof-enabled packages
just bench     # moon bench --target native
just ci        # everything
```

Library packages keep 100% test coverage
(`moon coverage analyze` reports no uncovered lines).
Benchmarks are recorded in `docs/benchmarks.md`.
