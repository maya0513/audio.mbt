///|
/// Errors raised by the FFT.
pub(all) suberror FftError {
  InvalidLength(Int32)
  InvalidBin(Int32)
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

///|
/// FFT of a real-valued signal, computed with a single half-size
/// complex FFT by packing the even samples into the real parts
/// and the odd samples into the imaginary parts. The result is
/// identical (to floating-point round-off) to `fft` of the
/// complex embedding, at about half the cost. The length must
/// be a power of two.
pub fn fft_real(samples : Array[Double]) -> Array[Complex] raise FftError {
  let n = samples.length()
  if !is_power_of_two(n) {
    raise FftError::InvalidLength(n)
  }
  if n == 1 {
    return [{ re: samples[0], im: 0.0, }]
  }
  let m = n / 2
  let bits = log2_int(m)
  // Pack the even samples into the real parts and the odd
  // samples into the imaginary parts, in bit-reversed order,
  // and run the shared transform directly: this is the same
  // half-size FFT that `fft` of the packed complex array
  // computes (same arithmetic), without materializing the
  // packed array or its complex result.
  let res : Array[Double] = Array::make(m, 0.0)
  let ims : Array[Double] = Array::make(m, 0.0)
  for j in 0..<m {
    let r = bit_reverse(j, bits)
    res.unsafe_set(r, samples[2 * j])
    ims.unsafe_set(r, samples[2 * j + 1])
  }
  transform(res, ims, m)
  let out : Array[Complex] = Array::make(n, Complex::zero())
  for k in 0..<m {
    let zkr = res.unsafe_get(k)
    let zki = ims.unsafe_get(k)
    // conj(Z[-k]): the mirrored index (m - k) % m, which is 0
    // for k == 0 and m - k otherwise.
    let mk = if k == 0 { 0 } else { m - k }
    let zmr = res.unsafe_get(mk)
    let zmi = -ims.unsafe_get(mk)
    // E = (Z[k] + conj(Z[-k])) / 2: DFT of the even samples.
    let er = 0.5 * (zkr + zmr)
    let ei = 0.5 * (zki + zmi)
    // O = -i (Z[k] - conj(Z[-k])) / 2: DFT of the odd samples.
    let dr = zkr - zmr
    let di = zki - zmi
    let or_ = 0.5 * di
    let oi = -0.5 * dr
    let angle = -2.0 * @math.PI * k.to_double() / n.to_double()
    let wr = @math.cos(angle)
    let wi = @math.sin(angle)
    let tr = or_ * wr - oi * wi
    let ti = or_ * wi + oi * wr
    out[k] = { re: er + tr, im: ei + ti, }
    out[k + m] = { re: er - tr, im: ei - ti, }
  }
  out
}

///|
fn chirp(n : Int32, m : Int32) -> Complex {
  let md = m.to_double()
  let angle = -@math.PI * md * md / n.to_double()
  { re: @math.cos(angle), im: @math.sin(angle), }
}

///|
/// Bluestein's algorithm: an arbitrary-length DFT expressed as
/// a convolution, evaluated with the power-of-two `fft`.
fn bluestein(input : Array[Complex]) -> Array[Complex] raise FftError {
  let n = input.length()
  let mut size = 1
  while size < 2 * n - 1 {
    size = size * 2
  }
  // The chirp factors are a pure function of (n, j): evaluate
  // each once into a table instead of three times (for `a`,
  // for `b` and for the output scaling).
  let chirps : Array[Complex] = Array::make(n, Complex::zero())
  for j in 0..<n {
    chirps[j] = chirp(n, j)
  }
  let a : Array[Complex] = Array::make(size, Complex::zero())
  for j in 0..<n {
    a[j] = input[j].mul(chirps[j])
  }
  let b : Array[Complex] = Array::make(size, Complex::zero())
  b[0] = { re: 1.0, im: 0.0, }
  for m in 1..<n {
    let c = chirps[m].conj()
    b[m] = c
    b[size - m] = c
  }
  let fa = fft(a)
  let fb = fft(b)
  let prod : Array[Complex] = Array::make(size, Complex::zero())
  for i in 0..<size {
    prod[i] = fa[i].mul(fb[i])
  }
  // `ifft` includes the 1/size factor, so its output is the
  // circular convolution itself; no rescaling is needed.
  let conv = ifft(prod)
  let out : Array[Complex] = Array::make(n, Complex::zero())
  for k in 0..<n {
    out[k] = conv[k].mul(chirps[k])
  }
  out
}

///|
/// Discrete Fourier transform of any positive length. Power-of-
/// two lengths use `fft`; other lengths use Bluestein's
/// algorithm. Raises `FftError::InvalidLength` for empty input.
pub fn dft(input : Array[Complex]) -> Array[Complex] raise FftError {
  let n = input.length()
  if n == 0 {
    raise FftError::InvalidLength(0)
  }
  if is_power_of_two(n) {
    fft(input)
  } else {
    bluestein(input)
  }
}

///|
/// DCT-II, unnormalised apart from the factor 2:
/// `X[k] = 2 * sum_n x[n] cos(pi k (2n + 1) / (2N))`. Direct
/// O(N^2) evaluation; any positive length. Together with
/// `dct3`, `dct3(dct2(x)) = 2N x`.
pub fn dct2(input : Array[Double]) -> Array[Double] raise FftError {
  let n = input.length()
  if n == 0 {
    raise FftError::InvalidLength(0)
  }
  let out : Array[Double] = Array::make(n, 0.0)
  for k in 0..<n {
    let mut sum = 0.0
    for j in 0..<n {
      sum = sum +
        input[j] *
        @math.cos(
          @math.PI *
          k.to_double() *
          (2 * j + 1).to_double() /
          (2 * n).to_double(),
        )
    }
    out[k] = 2.0 * sum
  }
  out
}

///|
/// DCT-III, the companion transform of `dct2`:
/// `X[k] = x[0] + 2 * sum_{n>=1} x[n] cos(pi n (2k + 1) / (2N))`.
pub fn dct3(input : Array[Double]) -> Array[Double] raise FftError {
  let n = input.length()
  if n == 0 {
    raise FftError::InvalidLength(0)
  }
  let out : Array[Double] = Array::make(n, 0.0)
  for k in 0..<n {
    let mut sum = input[0]
    for j in 1..<n {
      sum = sum +
        2.0 *
        input[j] *
        @math.cos(
          @math.PI *
          j.to_double() *
          (2 * k + 1).to_double() /
          (2 * n).to_double(),
        )
    }
    out[k] = sum
  }
  out
}

///|
/// Evaluate a single DFT bin of a real signal with Goertzel's
/// algorithm: O(N) time and O(1) state, for when only one
/// frequency matters. `bin` must satisfy `0 <= bin < N`.
pub fn goertzel(
  samples : Array[Double],
  bin~ : Int32,
) -> Complex raise FftError {
  let n = samples.length()
  if n == 0 {
    raise FftError::InvalidLength(0)
  }
  if bin < 0 || bin >= n {
    raise FftError::InvalidBin(bin)
  }
  let w = 2.0 * @math.PI * bin.to_double() / n.to_double()
  let coeff = 2.0 * @math.cos(w)
  let cos_w = @math.cos(w)
  let sin_w = @math.sin(w)
  let mut s1 = 0.0
  let mut s2 = 0.0
  for x in samples {
    let s = x + coeff * s1 - s2
    s2 = s1
    s1 = s
  }
  // X[k] = e^{iw} (s1 - e^{-iw} s2), expanded into real parts.
  let re0 = s1 - cos_w * s2
  let im0 = sin_w * s2
  { re: cos_w * re0 - sin_w * im0, im: sin_w * re0 + cos_w * im0, }
}
