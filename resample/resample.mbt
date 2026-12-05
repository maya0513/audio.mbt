///|
/// Errors raised by resampling.
pub(all) suberror ResampleError {
  InvalidRate(Int32)
}

///|
/// Number of input samples on each side of the interpolation
/// point that the windowed-sinc kernel spans (before the
/// anti-aliasing stretch applied when downsampling).
fn kernel_half_width() -> Double {
  16.0
}

///|
/// Blackman window over the normalised offset `u` in -1..1.
fn kernel_window(u : Double) -> Double {
  0.42 + 0.5 * @math.cos(@math.PI * u) + 0.08 * @math.cos(2.0 * @math.PI * u)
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
/// Resample `samples` from `from_rate` to `to_rate` with a
/// windowed-sinc interpolator (Blackman window, 16-sample
/// half-width, stretched for anti-aliasing when downsampling).
/// The output length is `round(n * to_rate / from_rate)`.
///
/// Each output sample is normalised by the sum of the kernel
/// weights that contributed to it, so a constant signal comes
/// out exactly constant, including at the edges. The function
/// is pure: the rates are parameters, and no host or project
/// sample-rate notion is involved.
pub fn resample(
  samples : Array[Double],
  from_rate~ : Int32,
  to_rate~ : Int32,
) -> Array[Double] raise ResampleError {
  if from_rate <= 0 {
    raise ResampleError::InvalidRate(from_rate)
  }
  if to_rate <= 0 {
    raise ResampleError::InvalidRate(to_rate)
  }
  let n = samples.length()
  if n == 0 {
    return []
  }
  let ratio = to_rate.to_double() / from_rate.to_double()
  let out_len = (n.to_double() * ratio).round().to_int()
  // Anti-aliasing: when downsampling, the kernel is stretched
  // by 1/ratio and its amplitude scaled by ratio.
  let cutoff = if ratio < 1.0 { ratio } else { 1.0 }
  let half = kernel_half_width() / cutoff
  let out : Array[Double] = Array::make(out_len, 0.0)
  for m in 0..<out_len {
    let t = m.to_double() / ratio
    let lo = {
      let v = (t - half).ceil().to_int()
      if v < 0 {
        0
      } else {
        v
      }
    }
    let hi = {
      let v = (t + half).floor().to_int()
      if v > n - 1 {
        n - 1
      } else {
        v
      }
    }
    let mut sum = 0.0
    let mut wsum = 0.0
    for j in lo..<=hi {
      let d = t - j.to_double()
      let w = cutoff * sinc(cutoff * d) * kernel_window(d / half)
      sum = sum + samples[j] * w
      wsum = wsum + w
    }
    out[m] = if wsum == 0.0 { 0.0 } else { sum / wsum }
  }
  out
}
