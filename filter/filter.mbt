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
  cutoff~ : Double,
  sample_rate~ : Int32,
  q~ : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(cutoff, sample_rate, q)
  let w0 = 2.0 * @math.PI * cutoff / sample_rate.to_double()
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
  cutoff~ : Double,
  sample_rate~ : Int32,
  q~ : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(cutoff, sample_rate, q)
  let w0 = 2.0 * @math.PI * cutoff / sample_rate.to_double()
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

///|
/// Shared RBJ intermediate values.
fn rbj(cutoff : Double, sample_rate : Int32, q : Double) -> (Double, Double) {
  let w0 = 2.0 * @math.PI * cutoff / sample_rate.to_double()
  (@math.sin(w0) / (2.0 * q), @math.cos(w0))
}

///|
/// RBJ band-pass coefficients, constant 0 dB peak gain: the gain
/// at the centre frequency is exactly 1.
pub fn bandpass_peak_coeffs(
  cutoff~ : Double,
  sample_rate~ : Int32,
  q~ : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(cutoff, sample_rate, q)
  let (alpha, cos_w0) = rbj(cutoff, sample_rate, q)
  let a0 = 1.0 + alpha
  {
    b0: alpha / a0,
    b1: 0.0,
    b2: -alpha / a0,
    a1: -2.0 * cos_w0 / a0,
    a2: (1.0 - alpha) / a0,
  }
}

///|
/// RBJ band-pass coefficients, constant skirt gain: the gain at
/// the centre frequency is `q`.
pub fn bandpass_skirt_coeffs(
  cutoff~ : Double,
  sample_rate~ : Int32,
  q~ : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(cutoff, sample_rate, q)
  let w0 = 2.0 * @math.PI * cutoff / sample_rate.to_double()
  let alpha = @math.sin(w0) / (2.0 * q)
  let cos_w0 = @math.cos(w0)
  let a0 = 1.0 + alpha
  {
    b0: @math.sin(w0) / 2.0 / a0,
    b1: 0.0,
    b2: -@math.sin(w0) / 2.0 / a0,
    a1: -2.0 * cos_w0 / a0,
    a2: (1.0 - alpha) / a0,
  }
}

///|
/// RBJ notch coefficients: zero gain at the centre frequency,
/// unity gain at DC and Nyquist.
pub fn notch_coeffs(
  cutoff~ : Double,
  sample_rate~ : Int32,
  q~ : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(cutoff, sample_rate, q)
  let (alpha, cos_w0) = rbj(cutoff, sample_rate, q)
  let a0 = 1.0 + alpha
  {
    b0: 1.0 / a0,
    b1: -2.0 * cos_w0 / a0,
    b2: 1.0 / a0,
    a1: -2.0 * cos_w0 / a0,
    a2: (1.0 - alpha) / a0,
  }
}

///|
/// RBJ all-pass coefficients: unity magnitude at every frequency.
pub fn allpass_coeffs(
  cutoff~ : Double,
  sample_rate~ : Int32,
  q~ : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(cutoff, sample_rate, q)
  let (alpha, cos_w0) = rbj(cutoff, sample_rate, q)
  let a0 = 1.0 + alpha
  {
    b0: (1.0 - alpha) / a0,
    b1: -2.0 * cos_w0 / a0,
    b2: 1.0,
    a1: -2.0 * cos_w0 / a0,
    a2: (1.0 - alpha) / a0,
  }
}

///|
/// RBJ peaking EQ coefficients. `gain_db` is the boost (or cut,
/// when negative) at the centre frequency; 0 dB yields the
/// identity filter.
pub fn peaking_coeffs(
  cutoff~ : Double,
  sample_rate~ : Int32,
  q~ : Double,
  gain_db~ : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(cutoff, sample_rate, q)
  let (alpha, cos_w0) = rbj(cutoff, sample_rate, q)
  let a = @math.pow(10.0, gain_db / 40.0)
  let a0 = 1.0 + alpha / a
  {
    b0: (1.0 + alpha * a) / a0,
    b1: -2.0 * cos_w0 / a0,
    b2: (1.0 - alpha * a) / a0,
    a1: -2.0 * cos_w0 / a0,
    a2: (1.0 - alpha / a) / a0,
  }
}

///|
/// RBJ low-shelf coefficients. The shelf slope is set by `q`
/// (the cookbook's shelf is usually written with a slope
/// parameter; here the same `q` shape as the other designs is
/// used). `gain_db` is the shelf gain; 0 dB yields the identity.
pub fn lowshelf_coeffs(
  cutoff~ : Double,
  sample_rate~ : Int32,
  q~ : Double,
  gain_db~ : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(cutoff, sample_rate, q)
  let (alpha, cos_w0) = rbj(cutoff, sample_rate, q)
  let a = @math.pow(10.0, gain_db / 40.0)
  let t = 2.0 * a.sqrt() * alpha
  let a0 = a + 1.0 + (a - 1.0) * cos_w0 + t
  {
    b0: a * (a + 1.0 - (a - 1.0) * cos_w0 + t) / a0,
    b1: 2.0 * a * (a - 1.0 - (a + 1.0) * cos_w0) / a0,
    b2: a * (a + 1.0 - (a - 1.0) * cos_w0 - t) / a0,
    a1: -2.0 * (a - 1.0 + (a + 1.0) * cos_w0) / a0,
    a2: (a + 1.0 + (a - 1.0) * cos_w0 - t) / a0,
  }
}

///|
/// RBJ high-shelf coefficients; see `lowshelf_coeffs`.
pub fn highshelf_coeffs(
  cutoff~ : Double,
  sample_rate~ : Int32,
  q~ : Double,
  gain_db~ : Double,
) -> BiquadCoeffs raise FilterError {
  check_design(cutoff, sample_rate, q)
  let (alpha, cos_w0) = rbj(cutoff, sample_rate, q)
  let a = @math.pow(10.0, gain_db / 40.0)
  let t = 2.0 * a.sqrt() * alpha
  let a0 = a + 1.0 - (a - 1.0) * cos_w0 + t
  {
    b0: a * (a + 1.0 + (a - 1.0) * cos_w0 + t) / a0,
    b1: -2.0 * a * (a - 1.0 + (a + 1.0) * cos_w0) / a0,
    b2: a * (a + 1.0 + (a - 1.0) * cos_w0 - t) / a0,
    a1: 2.0 * (a - 1.0 - (a + 1.0) * cos_w0) / a0,
    a2: (a + 1.0 - (a - 1.0) * cos_w0 - t) / a0,
  }
}

///|
/// Simultaneous outputs of one SVF step.
#derive(Eq, Debug)
pub(all) struct SvfOutput {
  low : Double
  band : Double
  high : Double
}

///|
/// A state-variable filter in the trapezoidal-integrator form
/// (Zavalishin / Cytomic): two integrators with a feedback path,
/// producing low-pass, band-pass and high-pass outputs from the
/// same state. Unlike the Direct Form I biquad, the outputs
/// satisfy `x = low + k * band + high` exactly at every step,
/// with `k = 1 / q`.
pub struct Svf {
  g : Double
  k : Double
  a1 : Double
  a2 : Double
  a3 : Double
  mut ic1 : Double
  mut ic2 : Double
}

///|
/// Create an SVF. Raises `FilterError` like the biquad designs.
pub fn Svf::new(
  cutoff~ : Double,
  sample_rate~ : Int32,
  q~ : Double,
) -> Svf raise FilterError {
  check_design(cutoff, sample_rate, q)
  let g = @math.tan(@math.PI * cutoff / sample_rate.to_double())
  let k = 1.0 / q
  let a1 = 1.0 / (1.0 + g * (g + k))
  let a2 = g * a1
  let a3 = g * a2
  { g, k, a1, a2, a3, ic1: 0.0, ic2: 0.0, }
}

///|
/// Zero the filter state.
pub fn Svf::reset(self : Svf) -> Unit {
  self.ic1 = 0.0
  self.ic2 = 0.0
}

///|
/// Process one sample, returning all three outputs.
pub fn Svf::process(self : Svf, x : Double) -> SvfOutput {
  let v3 = x - self.ic2
  let v1 = self.a1 * self.ic1 + self.a2 * v3
  let v2 = self.ic2 + self.a2 * self.ic1 + self.a3 * v3
  self.ic1 = 2.0 * v1 - self.ic1
  self.ic2 = 2.0 * v2 - self.ic2
  { low: v2, band: v1, high: x - self.k * v1 - v2, }
}

///|
/// Process a block, returning (low, band, high) arrays.
pub fn Svf::process_block(
  self : Svf,
  input : Array[Double],
) -> (Array[Double], Array[Double], Array[Double]) {
  // Specialized loop (same arithmetic in the same order as
  // repeated `process`): coefficients and state are held in
  // locals and no per-sample `SvfOutput` is constructed.
  let a1 = self.a1
  let a2 = self.a2
  let a3 = self.a3
  let k = self.k
  let mut ic1 = self.ic1
  let mut ic2 = self.ic2
  let low : Array[Double] = Array::make(input.length(), 0.0)
  let band : Array[Double] = Array::make(input.length(), 0.0)
  let high : Array[Double] = Array::make(input.length(), 0.0)
  for i in 0..<input.length() {
    let x = input[i]
    let v3 = x - ic2
    let v1 = a1 * ic1 + a2 * v3
    let v2 = ic2 + a2 * ic1 + a3 * v3
    ic1 = 2.0 * v1 - ic1
    ic2 = 2.0 * v2 - ic2
    low[i] = v2
    band[i] = v1
    high[i] = x - k * v1 - v2
  }
  self.ic1 = ic1
  self.ic2 = ic2
  (low, band, high)
}

///|
/// A one-pole low-pass filter: `y += a * (x - y)` with
/// `a = 1 - exp(-2 pi f / fs)`, the exact pole placement for the
/// requested cutoff.
pub struct OnePoleLowpass {
  a : Double
  mut y : Double
}

///|
/// Create a one-pole low-pass filter.
pub fn OnePoleLowpass::new(
  cutoff~ : Double,
  sample_rate~ : Int32,
) -> OnePoleLowpass raise FilterError {
  check_design(cutoff, sample_rate, 1.0)
  let a = 1.0 - @math.exp(-2.0 * @math.PI * cutoff / sample_rate.to_double())
  { a, y: 0.0, }
}

///|
/// Zero the filter state.
pub fn OnePoleLowpass::reset(self : OnePoleLowpass) -> Unit {
  self.y = 0.0
}

///|
/// Current output value.
pub fn OnePoleLowpass::value(self : OnePoleLowpass) -> Double {
  self.y
}

///|
/// Process one sample.
pub fn OnePoleLowpass::process(self : OnePoleLowpass, x : Double) -> Double {
  self.y = self.y + self.a * (x - self.y)
  self.y
}

///|
/// Process a block of samples, returning a new array.
pub fn OnePoleLowpass::process_block(
  self : OnePoleLowpass,
  input : Array[Double],
) -> Array[Double] {
  // Specialized loop (same arithmetic in the same order as
  // repeated `process`): coefficient and state are locals.
  let a = self.a
  let mut y = self.y
  let out : Array[Double] = Array::make(input.length(), 0.0)
  for i in 0..<input.length() {
    y = y + a * (input[i] - y)
    out[i] = y
  }
  self.y = y
  out
}

///|
/// A DC blocker: a one-pole high-pass,
/// `y[n] = x[n] - x[n-1] + r * y[n-1]` with
/// `r = exp(-2 pi f / fs)`. Constant input decays to zero.
pub struct DcBlocker {
  r : Double
  mut x1 : Double
  mut y1 : Double
}

///|
/// Create a DC blocker with the given corner frequency.
pub fn DcBlocker::new(
  cutoff~ : Double,
  sample_rate~ : Int32,
) -> DcBlocker raise FilterError {
  check_design(cutoff, sample_rate, 1.0)
  let r = @math.exp(-2.0 * @math.PI * cutoff / sample_rate.to_double())
  { r, x1: 0.0, y1: 0.0, }
}

///|
/// Zero the filter state.
pub fn DcBlocker::reset(self : DcBlocker) -> Unit {
  self.x1 = 0.0
  self.y1 = 0.0
}

///|
/// Process one sample.
pub fn DcBlocker::process(self : DcBlocker, x : Double) -> Double {
  let y = x - self.x1 + self.r * self.y1
  self.x1 = x
  self.y1 = y
  y
}

///|
/// Process a block of samples, returning a new array.
pub fn DcBlocker::process_block(
  self : DcBlocker,
  input : Array[Double],
) -> Array[Double] {
  // Specialized loop (same arithmetic in the same order as
  // repeated `process`): coefficient and state are locals.
  let r = self.r
  let mut x1 = self.x1
  let mut y1 = self.y1
  let out : Array[Double] = Array::make(input.length(), 0.0)
  for i in 0..<input.length() {
    let x = input[i]
    let y = x - x1 + r * y1
    x1 = x
    y1 = y
    out[i] = y
  }
  self.x1 = x1
  self.y1 = y1
  out
}
