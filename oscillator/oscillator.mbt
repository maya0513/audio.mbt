///|
/// Errors raised by oscillator construction.
pub(all) suberror OscillatorError {
  InvalidFrequency(Double)
  InvalidSampleRate(Int32)
  EmptyTable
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
/// The polynomial band-limited step correction (polyBLEP) for
/// a discontinuity at phase 0, over one phase step `dt`. It is
/// zero except within one step of the discontinuity, where it
/// pulls the naive value toward the step midpoint.
fn poly_blep(t : Double, dt : Double) -> Double {
  if t < dt {
    let u = t / dt
    2.0 * u - u * u - 1.0
  } else if t > 1.0 - dt {
    let u = (t - 1.0) / dt
    u * u + 2.0 * u + 1.0
  } else {
    0.0
  }
}

///|
/// One oscillator sample with polyBLEP correction applied to
/// the discontinuous waveforms (square and sawtooth).
/// `waveform_value` stays naive; the correction lives here,
/// where the phase step is known. For a zero or very large
/// step the naive value is returned.
fn osc_sample(waveform : Waveform, phase : Double, dt : Double) -> Double {
  let naive = waveform_value(waveform, phase)
  if dt <= 0.0 || dt >= 0.5 {
    naive
  } else {
    let p = phase - phase.floor()
    match waveform {
      Square => {
        let shifted = p + 0.5
        let wrapped = shifted - shifted.floor()
        naive + poly_blep(p, dt) - poly_blep(wrapped, dt)
      }
      Sawtooth => naive - poly_blep(p, dt)
      _ => naive
    }
  }
}

///|
/// Produce the next sample and advance the phase.
pub fn Oscillator::next_sample(self : Oscillator) -> Double {
  let value = osc_sample(self.waveform, self.phase, self.phase_increment())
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
    out[i] = osc_sample(self.waveform, phase, increment)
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
  mut pink_b0 : Double
  mut pink_b1 : Double
  mut pink_b2 : Double
  mut pink_b3 : Double
  mut pink_b4 : Double
  mut pink_b5 : Double
  mut pink_b6 : Double
  mut brown : Double
}

///|
/// Create a noise generator from a seed. Seed 0 is remapped to a
/// fixed non-zero constant, because 0 is a fixed point of the LCG
/// multiplier step before the increment is added.
pub fn NoiseGenerator::new(seed : UInt32) -> NoiseGenerator {
  {
    state: if seed == 0U {
      0x9E3779B9U
    } else {
      seed
    },
    pink_b0: 0.0,
    pink_b1: 0.0,
    pink_b2: 0.0,
    pink_b3: 0.0,
    pink_b4: 0.0,
    pink_b5: 0.0,
    pink_b6: 0.0,
    brown: 0.0,
  }
}

///|
/// Next noise sample in -1.0..1.0.
pub fn NoiseGenerator::next_sample(self : NoiseGenerator) -> Double {
  self.state = self.state * 1664525U + 1013904223U
  self.state.to_double() / 4294967296.0 * 2.0 - 1.0
}

///|
/// Next pink-noise sample (Paul Kellet's filter bank over the
/// white-noise source), scaled by an approximate normalisation
/// factor so the output stays near the -1.0..1.0 range. The
/// pink state is independent of the brown state; both advance
/// the shared white-noise source.
pub fn NoiseGenerator::next_pink_sample(self : NoiseGenerator) -> Double {
  let white = self.next_sample()
  self.pink_b0 = 0.99886 * self.pink_b0 + white * 0.0555179
  self.pink_b1 = 0.99332 * self.pink_b1 + white * 0.0750759
  self.pink_b2 = 0.96900 * self.pink_b2 + white * 0.1538520
  self.pink_b3 = 0.86650 * self.pink_b3 + white * 0.3104856
  self.pink_b4 = 0.55000 * self.pink_b4 + white * 0.5329522
  self.pink_b5 = -0.7616 * self.pink_b5 - white * 0.0168980
  let pink = self.pink_b0 +
    self.pink_b1 +
    self.pink_b2 +
    self.pink_b3 +
    self.pink_b4 +
    self.pink_b5 +
    self.pink_b6 +
    white * 0.115926
  self.pink_b6 = white * 0.115926
  pink * 0.11
}

///|
/// Next brown-noise sample: the white source through a leaky
/// integrator, scaled by the customary factor 3.5.
pub fn NoiseGenerator::next_brown_sample(self : NoiseGenerator) -> Double {
  let white = self.next_sample()
  self.brown = (self.brown + 0.02 * white) / 1.02
  self.brown * 3.5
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

///|
/// Render `count` pink-noise samples from a fresh generator.
pub fn pink_noise(seed : UInt32, count : Int32) -> Array[Double] {
  let gen = NoiseGenerator::new(seed)
  let out : Array[Double] = []
  for _ in 0..<count {
    out.push(gen.next_pink_sample())
  }
  out
}

///|
/// Render `count` brown-noise samples from a fresh generator.
pub fn brown_noise(seed : UInt32, count : Int32) -> Array[Double] {
  let gen = NoiseGenerator::new(seed)
  let out : Array[Double] = []
  for _ in 0..<count {
    out.push(gen.next_brown_sample())
  }
  out
}

///|
/// A wavetable oscillator: linear interpolation over one cycle
/// stored in a caller-supplied table. The table is used as-is
/// (no preset waveforms are bundled); an empty table raises
/// `OscillatorError::EmptyTable`.
pub struct TableOscillator {
  table : Array[Double]
  frequency : Double
  sample_rate : Int32
  mut phase : Double
}

///|
/// Create a table oscillator over `table`.
pub fn TableOscillator::new(
  table : Array[Double],
  frequency~ : Double,
  sample_rate~ : Int32,
) -> TableOscillator raise OscillatorError {
  if frequency < 0.0 {
    raise OscillatorError::InvalidFrequency(frequency)
  }
  if sample_rate <= 0 {
    raise OscillatorError::InvalidSampleRate(sample_rate)
  }
  if table.is_empty() {
    raise OscillatorError::EmptyTable
  }
  { table, frequency, sample_rate, phase: 0.0, }
}

///|
/// Phase advance per sample, in cycles: frequency / sample_rate.
pub fn TableOscillator::phase_increment(self : TableOscillator) -> Double {
  self.frequency / self.sample_rate.to_double()
}

///|
/// Current phase in 0.0..1.0.
pub fn TableOscillator::phase(self : TableOscillator) -> Double {
  self.phase
}

///|
/// Reset the phase to 0.
pub fn TableOscillator::reset(self : TableOscillator) -> Unit {
  self.phase = 0.0
}

///|
/// Produce the next sample (linear interpolation between table
/// entries, wrapping at the end) and advance the phase.
pub fn TableOscillator::next_sample(self : TableOscillator) -> Double {
  let len = self.table.length()
  let pos = self.phase * len.to_double()
  let index = pos.floor().to_int()
  let frac = pos - index.to_double()
  let a = self.table[index]
  let b = self.table[(index + 1) % len]
  let value = a + (b - a) * frac
  let advanced = self.phase + self.phase_increment()
  self.phase = advanced - advanced.floor()
  value
}

///|
/// Render `count` samples into a new array.
pub fn TableOscillator::render(
  self : TableOscillator,
  count : Int32,
) -> Array[Double] {
  if count <= 0 {
    return []
  }
  let out : Array[Double] = Array::make(count, 0.0)
  for i in 0..<count {
    out[i] = self.next_sample()
  }
  out
}
