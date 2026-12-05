# maya0513/audio

Foundational audio DSP library, written in pure MoonBit.
In-memory only: no FFI, no file IO, no async, so every package
builds and tests on all targets (wasm, wasm-gc, js, native).

Internal sample representation is `Double` (`Array[Double]`),
following the Sample / Frame / Signal separation of Rust's dasp
and the API surface of the pure-MoonBit `moonbit-dsp` package.

**Status: not published.** This repository is local-only for now;
it is not on GitHub or mooncakes.io.

## Scope and non-goals

This library is a set of foundational building blocks for audio
signal processing over neutral in-memory data: unit samples,
buffers of samples, and byte streams. Everything is a pure
function over that data: no IO, no FFI, no async, and failures
are explicit typed errors rather than panics or silent
coercion.

The boundary, in one list:

- In scope: unit-sample conversion, in-memory buffers, signal
  generation (oscillators, noise), envelopes, filters, ring
  buffers, window functions, FFT, and an in-memory WAV codec.
- The outside world is out of scope. Audio devices, realtime
  streaming and file IO never appear here; hosts move bytes
  and samples across the boundary.
- Application semantics are out of scope. Tracks, clips,
  sequencing, mixing desks, effect chains and plug-in hosting
  are interpretations layered over these primitives by other
  libraries, not primitives themselves.
- There is no spectral processing beyond the transform
  itself: no STFT, no phase vocoding, no spectral editing.
- Loudness-standard normalisation (LUFS and friends) is an
  application-level convention and is out of scope; the only
  normalisation here is scaling to an explicit numeric
  target.
- Music theory is out of scope. Pitch, scales and chords
  live in `maya0513/music`; this library only receives
  frequencies as `Double` hertz values. The two libraries
  never import each other; composition happens in libraries
  built on top of both.

Conditional areas, if they are ever added:

- Dynamics will be limited to detector and gain-computation
  building blocks: no presets, no automatic makeup gain, no
  side-chain routing, and no packaged effect units.
- Anything randomised (dither, coloured noise) will take an
  explicit seed and stay deterministic, like the existing
  noise generator; there is no global random source.
- WAV chunk metadata beyond the audio data itself (such as
  `smpl` loop points) will be exposed, if at all, only as raw
  numeric metadata kept separate from `AudioBuffer`, with no
  playback semantics attached.

## Packages

| Package | Contents |
|---|---|
| `maya0513/audio/sample` | Unit-sample conversions (Double <-> Int16/Int32/Float) with saturation, dB <-> linear gain. `clamp_int16` is proven. |
| `maya0513/audio/buffer` | Interleaved `AudioBuffer`: planar conversion, gain, mix, clip, peak / RMS. |
| `maya0513/audio/oscillator` | Phase-accumulator oscillator (sine / square / sawtooth / triangle) and a deterministic LCG white-noise generator. |
| `maya0513/audio/envelope` | ADSR envelope as a sample-stepped state machine. |
| `maya0513/audio/filter` | RBJ Audio EQ Cookbook biquads (low-pass / high-pass), Direct Form I processing. |
| `maya0513/audio/ringbuffer` | Fixed-capacity ring buffer. `normalize_index` is proven. |
| `maya0513/audio/window` | Rectangular / Hann / Hamming windows. |
| `maya0513/audio/fft` | Radix-2 FFT / IFFT over a `Complex` type, magnitude spectrum. Floating-point DSP is covered by tolerance tests, not proofs. |
| `maya0513/audio/wav` | In-memory WAV codec on `Bytes`: 16-bit PCM encode / decode (chunk skipping, header validation, roundtrip-tested). Float WAV and other bit depths are rejected explicitly. No file IO. |

## Example

```moonbit
let osc = @oscillator.Oscillator::new(@oscillator.Waveform::Sine, frequency=440.0, sample_rate=48000)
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
