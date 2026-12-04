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
  let out : Array[Complex] = Array::make(n, Complex::zero())
  for i in 0..<n {
    out[bit_reverse(i, bits)] = input[i]
  }
  let mut size = 2
  while size <= n {
    let half = size / 2
    // Twiddles depend only on the stage size, not on the block:
    // compute them once per stage instead of once per butterfly
    // (this removes most of the trig calls in the transform).
    let twiddles : Array[Complex] = Array::make(half, Complex::zero())
    for k in 0..<half {
      let angle = -2.0 * @math.PI * k.to_double() / size.to_double()
      twiddles[k] = { re: @math.cos(angle), im: @math.sin(angle), }
    }
    let mut start = 0
    while start < n {
      for k in 0..<half {
        let even = out[start + k]
        let odd = out[start + k + half].mul(twiddles[k])
        out[start + k] = even.add(odd)
        out[start + k + half] = even.sub(odd)
      }
      start = start + size
    }
    size = size * 2
  }
  out
}

///|
/// Inverse FFT, via conjugation: `ifft(x) = conj(fft(conj(x))) / n`.
/// The input length must be a power of two.
pub fn ifft(input : Array[Complex]) -> Array[Complex] raise FftError {
  let conjugated : Array[Complex] = []
  for v in input {
    conjugated.push(v.conj())
  }
  let transformed = fft(conjugated)
  let n = input.length().to_double()
  let out : Array[Complex] = []
  for v in transformed {
    out.push({ re: v.conj().re / n, im: v.conj().im / n, })
  }
  out
}

///|
/// One-sided magnitude spectrum of a real signal whose length is a
/// power of two: bins 0..=n/2, bin k at frequency k * fs / n.
pub fn magnitude_spectrum(
  samples : Array[Double],
) -> Array[Double] raise FftError {
  let complex : Array[Complex] = []
  for v in samples {
    complex.push({ re: v, im: 0.0, })
  }
  let transformed = fft(complex)
  let out : Array[Double] = []
  for k in 0..<=(samples.length() / 2) {
    out.push(transformed[k].magnitude())
  }
  out
}
