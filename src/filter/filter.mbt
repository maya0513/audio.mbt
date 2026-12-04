///|
/// Errors raised by filter design.
pub(all) suberror FilterError {
  InvalidFrequency(Double)
  InvalidSampleRate(Int32)
  InvalidQ(Double)
}

///|
/// Coefficients of a biquad section, normalized so a0 = 1:
/// `y[n] = b0 x[n] + b1 x[n-1] + b2 x[n-2] - a1 y[n-1] - a2 y[n-2]`.
#derive(Eq, Debug)
pub(all) struct BiquadCoeffs {
  b0 : Double
  b1 : Double
  b2 : Double
  a1 : Double
  a2 : Double
}

///|
fn check_design(
  frequency : Double,
  sample_rate : Int32,
  q : Double,
) -> Unit raise FilterError {
  if sample_rate <= 0 {
    raise FilterError::InvalidSampleRate(sample_rate)
  }
  if frequency <= 0.0 || frequency >= sample_rate.to_double() / 2.0 {
    raise FilterError::InvalidFrequency(frequency)
  }
  if q <= 0.0 {
    raise FilterError::InvalidQ(q)
  }
}

///|
/// RBJ Audio EQ Cookbook low-pass biquad coefficients.
pub fn lowpass_coeffs(
  frequency : Double,
  sample_rate : Int32,
  q : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(frequency, sample_rate, q)
  let w0 = 2.0 * @math.PI * frequency / sample_rate.to_double()
  let alpha = @math.sin(w0) / (2.0 * q)
  let cos_w0 = @math.cos(w0)
  let a0 = 1.0 + alpha
  {
    b0: (1.0 - cos_w0) / 2.0 / a0,
    b1: (1.0 - cos_w0) / a0,
    b2: (1.0 - cos_w0) / 2.0 / a0,
    a1: -2.0 * cos_w0 / a0,
    a2: (1.0 - alpha) / a0,
  }
}

///|
/// RBJ Audio EQ Cookbook high-pass biquad coefficients.
pub fn highpass_coeffs(
  frequency : Double,
  sample_rate : Int32,
  q : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(frequency, sample_rate, q)
  let w0 = 2.0 * @math.PI * frequency / sample_rate.to_double()
  let alpha = @math.sin(w0) / (2.0 * q)
  let cos_w0 = @math.cos(w0)
  let a0 = 1.0 + alpha
  {
    b0: (1.0 + cos_w0) / 2.0 / a0,
    b1: -(1.0 + cos_w0) / a0,
    b2: (1.0 + cos_w0) / 2.0 / a0,
    a1: -2.0 * cos_w0 / a0,
    a2: (1.0 - alpha) / a0,
  }
}

///|
/// A biquad filter in Direct Form I, with resettable state.
pub struct Biquad {
  coeffs : BiquadCoeffs
  mut x1 : Double
  mut x2 : Double
  mut y1 : Double
  mut y2 : Double
}

///|
/// Create a filter from coefficients, with zeroed state.
pub fn Biquad::new(coeffs : BiquadCoeffs) -> Biquad {
  { coeffs, x1: 0.0, x2: 0.0, y1: 0.0, y2: 0.0, }
}

///|
/// The coefficients in use.
pub fn Biquad::coeffs(self : Biquad) -> BiquadCoeffs {
  self.coeffs
}

///|
/// Zero the filter state.
pub fn Biquad::reset(self : Biquad) -> Unit {
  self.x1 = 0.0
  self.x2 = 0.0
  self.y1 = 0.0
  self.y2 = 0.0
}

///|
/// Process one sample.
pub fn Biquad::process(self : Biquad, x : Double) -> Double {
  let c = self.coeffs
  let y = c.b0 * x +
    c.b1 * self.x1 +
    c.b2 * self.x2 -
    c.a1 * self.y1 -
    c.a2 * self.y2
  self.x2 = self.x1
  self.x1 = x
  self.y2 = self.y1
  self.y1 = y
  y
}

///|
/// Process a block of samples, returning a new array.
pub fn Biquad::process_block(
  self : Biquad,
  input : Array[Double],
) -> Array[Double] {
  // Specialized loop (same arithmetic in the same order as
  // repeated `process`): coefficients and state are held in
  // locals and the output is allocated once instead of grown.
  let c = self.coeffs
  let b0 = c.b0
  let b1 = c.b1
  let b2 = c.b2
  let a1 = c.a1
  let a2 = c.a2
  let mut x1 = self.x1
  let mut x2 = self.x2
  let mut y1 = self.y1
  let mut y2 = self.y2
  let out : Array[Double] = Array::make(input.length(), 0.0)
  for i in 0..<input.length() {
    let x = input[i]
    let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
    x2 = x1
    x1 = x
    y2 = y1
    y1 = y
    out[i] = y
  }
  self.x1 = x1
  self.x2 = x2
  self.y1 = y1
  self.y2 = y2
  out
}
