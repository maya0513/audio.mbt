///|
/// Errors raised by the FFT.
pub(all) suberror FftError {
  InvalidLength(Int32)
}

///|
/// A double-precision complex number.
#derive(Eq, Debug)
pub(all) struct Complex {
  re : Double
  im : Double
}

///|
/// Construct a complex number.
pub fn Complex::new(re : Double, im : Double) -> Complex {
  { re, im, }
}

///|
/// The zero complex number.
pub fn Complex::zero() -> Complex {
  { re: 0.0, im: 0.0, }
}

///|
/// Complex addition.
pub fn Complex::add(self : Complex, other : Complex) -> Complex {
  { re: self.re + other.re, im: self.im + other.im, }
}

///|
/// Complex subtraction.
pub fn Complex::sub(self : Complex, other : Complex) -> Complex {
  { re: self.re - other.re, im: self.im - other.im, }
}

///|
/// Complex multiplication.
pub fn Complex::mul(self : Complex, other : Complex) -> Complex {
  {
    re: self.re * other.re - self.im * other.im,
    im: self.re * other.im + self.im * other.re,
  }
}

///|
/// Complex conjugate.
pub fn Complex::conj(self : Complex) -> Complex {
  { re: self.re, im: -self.im, }
}

///|
/// Magnitude (absolute value).
pub fn Complex::magnitude(self : Complex) -> Double {
  (self.re * self.re + self.im * self.im).sqrt()
}

///|
/// Whether `n` is a positive power of two.
pub fn is_power_of_two(n : Int32) -> Bool {
  n > 0 && (n & (n - 1)) == 0
}

///|
fn bit_reverse(index : Int32, bits : Int32) -> Int32 {
  let mut result = 0
  let mut value = index
  for _ in 0..<bits {
    result = (result << 1) | (value & 1)
    value = value >> 1
  }
  result
}

///|
fn log2_int(n : Int32) -> Int32 {
  let mut result = 0
  let mut value = n
  while value > 1 {
    value = value >> 1
    result = result + 1
  }
  result
}

///|
/// The butterfly stages, run in place on parallel real /
/// imaginary arrays that already hold the input in bit-reversed
/// order. All twiddles come from one table built once for the
/// largest stage (see `transform`), so the transform itself
/// makes no trig calls at all.
fn transform(res : Array[Double], ims : Array[Double], n : Int32) -> Unit {
  // One twiddle table for the largest stage, built once; the
  // twiddle for stage `size` and index `k` sits at
  // `k * (n / size)` in the table, because
  // exp(-2 pi i k / size) = exp(-2 pi i (k * n / size) / n).
  // Entries are evaluated with the same angle formula as the
  // largest stage used before, so results can differ from the
  // per-stage computation by about 1 ulp (well inside the
  // tolerances the FFT tests assert).
  let half_n = n / 2
  let tw_re : Array[Double] = Array::make(half_n, 0.0)
  let tw_im : Array[Double] = Array::make(half_n, 0.0)
  for k in 0..<half_n {
    let angle = -2.0 * @math.PI * k.to_double() / n.to_double()
    tw_re.unsafe_set(k, @math.cos(angle))
    tw_im.unsafe_set(k, @math.sin(angle))
  }
  let mut size = 2
  while size <= n {
    let half = size / 2
    let stride = n / size
    let mut start = 0
    while start < n {
      for k in 0..<half {
        let e = start + k
        let o = e + half
        let wr = tw_re.unsafe_get(k * stride)
        let wi = tw_im.unsafe_get(k * stride)
        let or_ = res.unsafe_get(o)
        let oi = ims.unsafe_get(o)
        let tr = or_ * wr - oi * wi
        let ti = or_ * wi + oi * wr
        let er = res.unsafe_get(e)
        let ei = ims.unsafe_get(e)
        res.unsafe_set(e, er + tr)
        ims.unsafe_set(e, ei + ti)
        res.unsafe_set(o, er - tr)
        ims.unsafe_set(o, ei - ti)
      }
      start = start + size
    }
    size = size * 2
  }
}

///|
/// Forward FFT (radix-2, iterative Cooley-Tukey). The input length
/// must be a power of two; raises `FftError::InvalidLength`
/// otherwise. The input array is not modified.
pub fn fft(input : Array[Complex]) -> Array[Complex] raise FftError {
  let n = input.length()
  if !is_power_of_two(n) {
    raise FftError::InvalidLength(n)
  }
  let bits = log2_int(n)
  // The transform runs on parallel real/imaginary arrays instead
  // of `Complex` values: the arithmetic is identical (same
  // operations in the same order), but no intermediate complex
  // values are constructed in the butterfly.
  let res : Array[Double] = Array::make(n, 0.0)
  let ims : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    let j = bit_reverse(i, bits)
    res.unsafe_set(j, input[i].re)
    ims.unsafe_set(j, input[i].im)
  }
  transform(res, ims, n)
  let out : Array[Complex] = Array::make(n, Complex::zero())
  for i in 0..<n {
    out[i] = { re: res.unsafe_get(i), im: ims.unsafe_get(i), }
  }
  out
}

///|
/// Inverse FFT, via conjugation: `ifft(x) = conj(fft(conj(x))) / n`.
/// The input length must be a power of two. The conjugations are
/// fused into the unpack / repack passes of the shared transform,
/// so no intermediate `Complex` arrays are built; the arithmetic
/// (operations and their order) is the same as composing `fft`
/// with conjugation.
pub fn ifft(input : Array[Complex]) -> Array[Complex] raise FftError {
  let n = input.length()
  if !is_power_of_two(n) {
    raise FftError::InvalidLength(n)
  }
  let bits = log2_int(n)
  let res : Array[Double] = Array::make(n, 0.0)
  let ims : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    let j = bit_reverse(i, bits)
    res.unsafe_set(j, input[i].re)
    ims.unsafe_set(j, -input[i].im)
  }
  transform(res, ims, n)
  let nd = n.to_double()
  let out : Array[Complex] = Array::make(n, Complex::zero())
  for i in 0..<n {
    out[i] = { re: res.unsafe_get(i) / nd, im: -ims.unsafe_get(i) / nd, }
  }
  out
}

///|
/// One-sided magnitude spectrum of a real signal whose length is a
/// power of two: bins 0..=n/2, bin k at frequency k * fs / n.
pub fn magnitude_spectrum(
  samples : Array[Double],
) -> Array[Double] raise FftError {
  let n = samples.length()
  if !is_power_of_two(n) {
    raise FftError::InvalidLength(n)
  }
  let bits = log2_int(n)
  // Feed the shared transform directly from the real samples
  // instead of materializing an `Array[Complex]` first.
  let res : Array[Double] = Array::make(n, 0.0)
  let ims : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    res.unsafe_set(bit_reverse(i, bits), samples[i])
  }
  transform(res, ims, n)
  let out : Array[Double] = Array::make(n / 2 + 1, 0.0)
  for k in 0..<=(n / 2) {
    let re = res.unsafe_get(k)
    let im = ims.unsafe_get(k)
    out[k] = (re * re + im * im).sqrt()
  }
  out
}
