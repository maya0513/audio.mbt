///|
/// Errors raised by oscillator construction.
pub(all) suberror OscillatorError {
  InvalidFrequency(Double)
  InvalidSampleRate(Int32)
}

///|
/// Waveform shapes produced by `Oscillator`.
#derive(Eq, Debug)
pub(all) enum Waveform {
  Sine
  Square
  Sawtooth
  Triangle
}

///|
/// The value of a waveform at a given phase in 0.0..1.0.
/// Phases outside that range are wrapped into it first.
pub fn waveform_value(waveform : Waveform, phase : Double) -> Double {
  let p = phase - phase.floor()
  match waveform {
    Sine => @math.sin(2.0 * @math.PI * p)
    Square => if p < 0.5 { 1.0 } else { -1.0 }
    Sawtooth => 2.0 * p - 1.0
    Triangle => if p < 0.5 { 4.0 * p - 1.0 } else { 3.0 - 4.0 * p }
  }
}

///|
/// A phase-accumulator oscillator. Deterministic: the same
/// construction and call sequence always yields the same samples.
pub struct Oscillator {
  waveform : Waveform
  frequency : Double
  sample_rate : Int32
  mut phase : Double
}

///|
/// Create an oscillator. Raises `OscillatorError` for a negative
/// frequency or a non-positive sample rate.
pub fn Oscillator::new(
  waveform : Waveform,
  frequency~ : Double,
  sample_rate~ : Int32,
) -> Oscillator raise OscillatorError {
  if frequency < 0.0 {
    raise OscillatorError::InvalidFrequency(frequency)
  }
  if sample_rate <= 0 {
    raise OscillatorError::InvalidSampleRate(sample_rate)
  }
  { waveform, frequency, sample_rate, phase: 0.0, }
}

///|
/// Phase advance per sample, in cycles: frequency / sample_rate.
pub fn Oscillator::phase_increment(self : Oscillator) -> Double {
  self.frequency / self.sample_rate.to_double()
}

///|
/// Current phase in 0.0..1.0.
pub fn Oscillator::phase(self : Oscillator) -> Double {
  self.phase
}

///|
/// Reset the phase to 0.
pub fn Oscillator::reset(self : Oscillator) -> Unit {
  self.phase = 0.0
}

///|
/// Produce the next sample and advance the phase.
pub fn Oscillator::next_sample(self : Oscillator) -> Double {
  let value = waveform_value(self.waveform, self.phase)
  let advanced = self.phase + self.phase_increment()
  self.phase = advanced - advanced.floor()
  value
}

///|
/// Render `count` samples into a new array.
pub fn Oscillator::render(self : Oscillator, count : Int32) -> Array[Double] {
  if count <= 0 {
    return []
  }
  // Specialized loop (same sample sequence as repeated
  // `next_sample`): the phase increment is hoisted out of the
  // loop and the output is allocated once instead of grown.
  let out : Array[Double] = Array::make(count, 0.0)
  let increment = self.phase_increment()
  let mut phase = self.phase
  for i in 0..<count {
    out[i] = waveform_value(self.waveform, phase)
    let advanced = phase + increment
    phase = advanced - advanced.floor()
  }
  self.phase = phase
  out
}

///|
/// A deterministic white-noise generator (a 32-bit LCG, the
/// Numerical Recipes constants). Same seed, same sequence, on
/// every target.
pub struct NoiseGenerator {
  mut state : UInt32
}

///|
/// Create a noise generator from a seed. Seed 0 is remapped to a
/// fixed non-zero constant, because 0 is a fixed point of the LCG
/// multiplier step before the increment is added.
pub fn NoiseGenerator::new(seed : UInt32) -> NoiseGenerator {
  { state: if seed == 0U { 0x9E3779B9U } else { seed }, }
}

///|
/// Next noise sample in -1.0..1.0.
pub fn NoiseGenerator::next_sample(self : NoiseGenerator) -> Double {
  self.state = self.state * 1664525U + 1013904223U
  self.state.to_double() / 4294967296.0 * 2.0 - 1.0
}

///|
/// Render `count` noise samples from a fresh generator with `seed`.
pub fn white_noise(seed : UInt32, count : Int32) -> Array[Double] {
  let gen = NoiseGenerator::new(seed)
  let out : Array[Double] = []
  for _ in 0..<count {
    out.push(gen.next_sample())
  }
  out
}
