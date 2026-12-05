// Numeric signal analysis. Every function returns plain
// numbers (counts, rates, bin indices); no note names, keys or
// other interpretations are produced here.

///|
/// Unnormalised autocorrelation for lags 0..=max_lag:
/// `r[k] = sum_n x[n] * x[n + k]`. `max_lag` is clamped to the
/// last valid lag; a negative `max_lag` or empty input yields
/// an empty array. `r[0]` is the signal energy.
pub fn autocorrelation(
  samples : Array[Double],
  max_lag~ : Int32,
) -> Array[Double] {
  let n = samples.length()
  if n == 0 || max_lag < 0 {
    return []
  }
  let top = if max_lag < n { max_lag } else { n - 1 }
  let out : Array[Double] = Array::make(top + 1, 0.0)
  for k in 0..<(top + 1) {
    let mut sum = 0.0
    for i in 0..<(n - k) {
      sum = sum + samples[i] * samples[i + k]
    }
    out[k] = sum
  }
  out
}

///|
/// Fraction of adjacent sample pairs whose signs differ, in
/// 0.0..1.0 (zero counts as non-negative). Fewer than two
/// samples yields 0.0.
pub fn zero_crossing_rate(samples : Array[Double]) -> Double {
  let n = samples.length()
  if n < 2 {
    return 0.0
  }
  let mut crossings = 0
  for i in 0..<(n - 1) {
    if (samples[i] < 0.0) != (samples[i + 1] < 0.0) {
      crossings = crossings + 1
    }
  }
  crossings.to_double() / (n - 1).to_double()
}

///|
/// Spectral centroid of a magnitude spectrum, in bin units:
/// the magnitude-weighted mean bin index. Empty input or an
/// all-zero spectrum yields 0.0.
pub fn spectral_centroid(magnitudes : Array[Double]) -> Double {
  let mut weighted = 0.0
  let mut total = 0.0
  for k in 0..<magnitudes.length() {
    weighted = weighted + k.to_double() * magnitudes[k]
    total = total + magnitudes[k]
  }
  if total == 0.0 {
    0.0
  } else {
    weighted / total
  }
}

///|
/// Spectral flatness: geometric mean over arithmetic mean of
/// the magnitudes, in 0.0..1.0 (1.0 for a flat spectrum). Any
/// non-positive magnitude makes the geometric mean zero, so
/// the flatness is 0.0; empty input also yields 0.0.
pub fn spectral_flatness(magnitudes : Array[Double]) -> Double {
  let n = magnitudes.length()
  if n == 0 {
    return 0.0
  }
  let mut log_sum = 0.0
  let mut sum = 0.0
  for v in magnitudes {
    if v <= 0.0 {
      return 0.0
    }
    log_sum = log_sum + @math.ln(v)
    sum = sum + v
  }
  // Every magnitude is positive here (non-positive values
  // returned 0.0 above), so the arithmetic mean is positive.
  let arithmetic = sum / n.to_double()
  @math.exp(log_sum / n.to_double()) / arithmetic
}
