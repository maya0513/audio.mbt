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
    res[j] = input[i].re
    ims[j] = input[i].im
  }
  let mut size = 2
  while size <= n {
    let half = size / 2
    // Twiddles depend only on the stage size, not on the block:
    // compute them once per stage instead of once per butterfly
    // (this removes most of the trig calls in the transform).
    let tw_re : Array[Double] = Array::make(half, 0.0)
    let tw_im : Array[Double] = Array::make(half, 0.0)
    for k in 0..<half {
      let angle = -2.0 * @math.PI * k.to_double() / size.to_double()
      tw_re[k] = @math.cos(angle)
      tw_im[k] = @math.sin(angle)
    }
    let mut start = 0
    while start < n {
      for k in 0..<half {
        let e = start + k
        let o = e + half
        let wr = tw_re[k]
        let wi = tw_im[k]
        let or_ = res[o]
        let oi = ims[o]
        let tr = or_ * wr - oi * wi
        let ti = or_ * wi + oi * wr
        let er = res[e]
        let ei = ims[e]
        res[e] = er + tr
        ims[e] = ei + ti
        res[o] = er - tr
        ims[o] = ei - ti
      }
      start = start + size
    }
    size = size * 2
  }
  let out : Array[Complex] = Array::make(n, Complex::zero())
  for i in 0..<n {
    out[i] = { re: res[i], im: ims[i], }
  }
  out
}

///|
/// Inverse FFT, via conjugation: `ifft(x) = conj(fft(conj(x))) / n`.
/// The input length must be a power of two.
pub fn ifft(input : Array[Complex]) -> Array[Complex] raise FftError {
  let n = input.length()
  let conjugated : Array[Complex] = Array::make(n, Complex::zero())
  for i in 0..<n {
    conjugated[i] = input[i].conj()
  }
  let transformed = fft(conjugated)
  let nd = n.to_double()
  let out : Array[Complex] = Array::make(n, Complex::zero())
  for i in 0..<n {
    let v = transformed[i].conj()
    out[i] = { re: v.re / nd, im: v.im / nd, }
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
  let complex : Array[Complex] = Array::make(n, Complex::zero())
  for i in 0..<n {
    complex[i] = { re: samples[i], im: 0.0, }
  }
  let transformed = fft(complex)
  let out : Array[Double] = Array::make(n / 2 + 1, 0.0)
  for k in 0..<=(n / 2) {
    out[k] = transformed[k].magnitude()
  }
  out
}
