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
fn gcd(a : Int32, b : Int32) -> Int32 {
  let mut x = a
  let mut y = b
  while y != 0 {
    let r = x % y
    x = y
    y = r
  }
  x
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
  // The kernel weight for output `m` and input `j` depends
  // only on `d = t - j`, where `t = m / ratio`. Since both
  // rates are integers, writing `m = q * phases + p` (with
  // `phases = to_rate / gcd` and `step = from_rate / gcd`)
  // gives `t = q * step + p / ratio` in exact arithmetic, so
  // the weights for one phase repeat every `phases` outputs.
  // When the phase count and the table size are modest, the
  // weights are tabulated once per phase instead of
  // evaluating sin/cos for every tap of every output. The
  // tabulated weights use the same formula; because `t` is
  // decomposed, `d` (and a boundary tap whose window weight
  // is ~0) can differ from the direct evaluation by about
  // 1 ulp, which the per-output weight normalisation
  // absorbs: a constant signal still comes out exactly
  // constant.
  let g = gcd(from_rate, to_rate)
  let phases = to_rate / g
  let table_size = phases.to_double() * (2.0 * half + 2.0)
  if phases <= 2048 && phases < out_len && table_size < 1000000.0 {
    let step = from_rate / g
    let table : Array[Array[Double]] = Array::make(phases, [])
    let starts : Array[Int32] = Array::make(phases, 0)
    for p in 0..<phases {
      let tp = p.to_double() / ratio
      let s_lo = (tp - half).ceil().to_int()
      let s_hi = (tp + half).floor().to_int()
      let ws : Array[Double] = Array::make(s_hi - s_lo + 1, 0.0)
      for s in s_lo..<=s_hi {
        let d = tp - s.to_double()
        ws[s - s_lo] = cutoff * sinc(cutoff * d) * kernel_window(d / half)
      }
      table[p] = ws
      starts[p] = s_lo
    }
    for m in 0..<out_len {
      let ws = table[m % phases]
      let base = m / phases * step + starts[m % phases]
      let mut sum = 0.0
      let mut wsum = 0.0
      for idx in 0..<ws.length() {
        let j = base + idx
        if j >= 0 && j < n {
          let w = ws.unsafe_get(idx)
          sum = sum + samples.unsafe_get(j) * w
          wsum = wsum + w
        }
      }
      out[m] = if wsum == 0.0 { 0.0 } else { sum / wsum }
    }
  } else {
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
        sum = sum + samples.unsafe_get(j) * w
        wsum = wsum + w
      }
      out[m] = if wsum == 0.0 { 0.0 } else { sum / wsum }
    }
  }
  out
}
