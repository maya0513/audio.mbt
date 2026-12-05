///|
/// Errors raised by sample conversion helpers.
pub(all) suberror SampleError {
  NonPositiveGain(Double)
}

///|
/// Clamp a unit sample to the range -1.0..=1.0. NaN passes through
/// unchanged (both comparisons are false), which callers that care
/// should screen out before conversion.
///
/// For example, `clamp_unit(2.0)` is `1.0` and `clamp_unit(-2.0)` is
/// `-1.0`.
pub fn clamp_unit(x : Double) -> Double {
  if x > 1.0 {
    1.0
  } else if x < -1.0 {
    -1.0
  } else {
    x
  }
}

///|
/// Clamp an integer to the signed 16-bit range. This is the proven
/// core of the integer conversions: `moon prove` discharges the
/// postcondition in `sample.mbtp`.
pub fn clamp_int16(
  v : Int32,
) -> Int32 where {
  proof_ensure: result => clamped_int16(result),
} {
  if v > 32767 {
    32767
  } else if v < -32768 {
    -32768
  } else {
    v
  }
}

///|
/// Convert a unit Double sample to a signed 16-bit integer sample.
/// Values outside -1.0..=1.0 saturate.
pub fn double_to_int16(x : Double) -> Int32 {
  clamp_int16((clamp_unit(x) * 32767.0).round().to_int())
}

///|
/// Convert a signed 16-bit integer sample to a unit Double sample.
/// -32768 maps to exactly -1.0.
pub fn int16_to_double(v : Int32) -> Double {
  clamp_int16(v).to_double() / 32768.0
}

///|
/// Convert a unit Double sample to a signed 32-bit integer sample.
/// Values outside -1.0..=1.0 saturate.
pub fn double_to_int32(x : Double) -> Int32 {
  let scaled = (clamp_unit(x) * 2147483647.0).round()
  if scaled >= 2147483647.0 {
    2147483647
  } else if scaled <= -2147483647.0 {
    -2147483647 - 1
  } else {
    scaled.to_int()
  }
}

///|
/// Convert a signed 32-bit integer sample to a unit Double sample.
/// The minimum value maps to exactly -1.0.
pub fn int32_to_double(v : Int32) -> Double {
  v.to_double() / 2147483648.0
}

///|
/// Convert a unit Double sample to Float, saturating to -1.0..=1.0.
pub fn double_to_float(x : Double) -> Float {
  Float::from_double(clamp_unit(x))
}

///|
/// Convert a Float sample to Double.
pub fn float_to_double(x : Float) -> Double {
  x.to_double()
}

///|
/// Convert a gain in decibels to a linear amplitude multiplier.
pub fn db_to_gain(db : Double) -> Double {
  @math.pow(10.0, db / 20.0)
}

///|
/// Convert a linear amplitude multiplier to decibels.
/// Raises `SampleError::NonPositiveGain` for gain <= 0.
pub fn gain_to_db(gain : Double) -> Double raise SampleError {
  if gain <= 0.0 {
    raise SampleError::NonPositiveGain(gain)
  }
  20.0 * @math.log10(gain)
}

///|
/// A deterministic TPDF dither source for quantisation. Uses
/// the same 32-bit LCG as the oscillator package's noise
/// generator (duplicated here to keep this package free of
/// dependencies): same seed, same sequence, on every target.
/// Seed 0 is remapped to a fixed non-zero constant, because 0
/// is a fixed point of the LCG.
pub struct Ditherer {
  mut state : UInt32
}

///|
/// Create a ditherer from a seed.
pub fn Ditherer::new(seed : UInt32) -> Ditherer {
  { state: if seed == 0U { 0x9E3779B9U } else { seed }, }
}

///|
fn Ditherer::next_uniform(self : Ditherer) -> Double {
  self.state = self.state * 1664525U + 1013904223U
  self.state.to_double() / 4294967296.0
}

///|
/// A triangular-PDF dither value in -1.0..1.0 (the difference
/// of two independent uniform values), in units of one LSB of
/// the target quantisation.
fn Ditherer::next_tpdf(self : Ditherer) -> Double {
  self.next_uniform() - self.next_uniform()
}

///|
/// Quantise a unit sample to Int16 with TPDF dither applied
/// first. Dither decorrelates the quantisation error from the
/// signal at the cost of about one LSB of noise.
pub fn Ditherer::quantize_int16(self : Ditherer, x : Double) -> Int32 {
  double_to_int16(x + self.next_tpdf() / 32767.0)
}

///|
/// Quantise a unit sample to Int32 with TPDF dither.
pub fn Ditherer::quantize_int32(self : Ditherer, x : Double) -> Int32 {
  double_to_int32(x + self.next_tpdf() / 2147483647.0)
}
