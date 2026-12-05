///|
/// Errors raised by FIR design.
pub(all) suberror FirError {
  InvalidTaps(Int32)
  InvalidCutoff(Double)
  InvalidSampleRate(Int32)
}

///|
fn check_fir(
  taps : Int32,
  cutoff : Double,
  sample_rate : Int32,
) -> Unit raise FirError {
  if taps <= 0 {
    raise FirError::InvalidTaps(taps)
  }
  if sample_rate <= 0 {
    raise FirError::InvalidSampleRate(sample_rate)
  }
  if cutoff <= 0.0 || cutoff >= sample_rate.to_double() / 2.0 {
    raise FirError::InvalidCutoff(cutoff)
  }
}

///|
fn sinc(x : Double) -> Double {
  if x == 0.0 {
    1.0
  } else {
    let px = @math.PI * x
    @math.sin(px) / px
  }
}

///|
/// Design a windowed-sinc low-pass FIR filter with `taps`
/// coefficients. The result is normalised to unity DC gain.
/// The window is applied symmetrically, so the filter has
/// exact linear phase.
pub fn design_lowpass(
  taps~ : Int32,
  cutoff~ : Double,
  sample_rate~ : Int32,
  kind~ : @window.WindowKind,
) -> Array[Double] raise {
  check_fir(taps, cutoff, sample_rate)
  // `make_window` cannot fail here: `taps` was just validated.
  let w = @window.make_window(kind, taps)
  let fc = cutoff / sample_rate.to_double()
  let mid = (taps - 1).to_double() / 2.0
  let out : Array[Double] = Array::make(taps, 0.0)
  let mut sum = 0.0
  for i in 0..<taps {
    let h = 2.0 * fc * sinc(2.0 * fc * (i.to_double() - mid)) * w[i]
    out[i] = h
    sum = sum + h
  }
  for i in 0..<taps {
    out[i] = out[i] / sum
  }
  out
}

///|
/// Design a windowed-sinc high-pass FIR filter by spectral
/// inversion of the matching low-pass. `taps` must be odd, so
/// the inverted filter keeps an exact null at Nyquist.
pub fn design_highpass(
  taps~ : Int32,
  cutoff~ : Double,
  sample_rate~ : Int32,
  kind~ : @window.WindowKind,
) -> Array[Double] raise {
  check_fir(taps, cutoff, sample_rate)
  if taps % 2 == 0 {
    raise FirError::InvalidTaps(taps)
  }
  let out = design_lowpass(taps~, cutoff~, sample_rate~, kind~)
  let mid = (taps - 1) / 2
  for i in 0..<taps {
    out[i] = -out[i]
  }
  out[mid] = out[mid] + 1.0
  out
}

///|
/// Direct linear convolution: the output has
/// `signal.length() + kernel.length() - 1` samples. If either
/// input is empty, the output is empty.
pub fn convolve(
  signal : Array[Double],
  kernel : Array[Double],
) -> Array[Double] {
  if signal.is_empty() || kernel.is_empty() {
    return []
  }
  let out : Array[Double] = Array::make(
    signal.length() + kernel.length() - 1,
    0.0,
  )
  for i in 0..<signal.length() {
    let x = signal[i]
    for j in 0..<kernel.length() {
      out[i + j] = out[i + j] + x * kernel[j]
    }
  }
  out
}

///|
/// Linear convolution evaluated with the FFT (zero-padded to a
/// power of two). Agrees with `convolve` to floating-point
/// round-off; preferable for long kernels.
pub fn convolve_fft(
  signal : Array[Double],
  kernel : Array[Double],
) -> Array[Double] raise @fft.FftError {
  if signal.is_empty() || kernel.is_empty() {
    return []
  }
  let total = signal.length() + kernel.length() - 1
  let mut size = 1
  while size < total {
    size = size * 2
  }
  let a : Array[@fft.Complex] = Array::make(size, @fft.Complex::zero())
  for i in 0..<signal.length() {
    a[i] = { re: signal[i], im: 0.0, }
  }
  let b : Array[@fft.Complex] = Array::make(size, @fft.Complex::zero())
  for i in 0..<kernel.length() {
    b[i] = { re: kernel[i], im: 0.0, }
  }
  let fa = @fft.fft(a)
  let fb = @fft.fft(b)
  let prod : Array[@fft.Complex] = Array::make(size, @fft.Complex::zero())
  for i in 0..<size {
    prod[i] = fa[i].mul(fb[i])
  }
  let conv = @fft.ifft(prod)
  let out : Array[Double] = Array::make(total, 0.0)
  for i in 0..<total {
    out[i] = conv[i].re
  }
  out
}
