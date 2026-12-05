///|
/// Errors raised by window generation.
pub(all) suberror WindowError {
  InvalidLength(Int32)
  IndexOutOfRange(index~ : Int32, length~ : Int32)
}

///|
/// Window shapes for spectral analysis and FIR design. `Kaiser`
/// carries the beta parameter of the Kaiser window (larger beta
/// trades a wider main lobe for deeper side-lobe suppression;
/// beta 0 is the rectangular window).
#derive(Eq, Debug)
pub(all) enum WindowKind {
  Rectangular
  Hann
  Hamming
  Blackman
  BlackmanHarris
  FlatTop
  Bartlett
  Welch
  Kaiser(Double)
}

///|
/// Modified Bessel function of the first kind, order zero,
/// evaluated by its power series. Used by the Kaiser window.
fn bessel_i0(x : Double) -> Double {
  let y = x * x / 4.0
  let mut sum = 1.0
  let mut term = 1.0
  let mut k = 1
  while k < 100 {
    term = term * y / (k * k).to_double()
    sum = sum + term
    if term < sum * 1.0e-15 {
      break
    }
    k = k + 1
  }
  sum
}

///|
/// The value of a window of the given kind at position `index`
/// of `length`. A length-1 window is defined as 1.0 for every kind.
/// Raises `WindowError` for a non-positive length or an index
/// outside `0..<length`.
pub fn window_value(
  kind : WindowKind,
  length~ : Int32,
  index~ : Int32,
) -> Double raise WindowError {
  if length <= 0 {
    raise WindowError::InvalidLength(length)
  }
  if index < 0 || index >= length {
    raise WindowError::IndexOutOfRange(index~, length~)
  }
  if length == 1 {
    1.0
  } else {
    let phase = 2.0 * @math.PI * index.to_double() / (length - 1).to_double()
    match kind {
      Rectangular => 1.0
      Hann => 0.5 - 0.5 * @math.cos(phase)
      Hamming => 0.54 - 0.46 * @math.cos(phase)
      Blackman => 0.42 - 0.5 * @math.cos(phase) + 0.08 * @math.cos(2.0 * phase)
      BlackmanHarris =>
        0.35875 -
        0.48829 * @math.cos(phase) +
        0.14128 * @math.cos(2.0 * phase) -
        0.01168 * @math.cos(3.0 * phase)
      FlatTop =>
        0.21557895 -
        0.41663158 * @math.cos(phase) +
        0.277263158 * @math.cos(2.0 * phase) -
        0.083578947 * @math.cos(3.0 * phase) +
        0.006947368 * @math.cos(4.0 * phase)
      Bartlett => {
        let t = 2.0 * index.to_double() / (length - 1).to_double() - 1.0
        1.0 - t.abs()
      }
      Welch => {
        let t = 2.0 * index.to_double() / (length - 1).to_double() - 1.0
        1.0 - t * t
      }
      Kaiser(beta) => {
        let t = 2.0 * index.to_double() / (length - 1).to_double() - 1.0
        bessel_i0(beta * (1.0 - t * t).sqrt()) / bessel_i0(beta)
      }
    }
  }
}

///|
/// Generate a full window of the given kind and length.
pub fn make_window(
  kind : WindowKind,
  length : Int32,
) -> Array[Double] raise WindowError {
  if length <= 0 {
    raise WindowError::InvalidLength(length)
  }
  let out : Array[Double] = []
  for i in 0..<length {
    out.push(window_value(kind, length~, index=i))
  }
  out
}

///|
/// Multiply a signal by a window of the given kind, returning a
/// new array.
pub fn apply_window(
  samples : Array[Double],
  kind : WindowKind,
) -> Array[Double] raise WindowError {
  let w = make_window(kind, samples.length())
  let out : Array[Double] = []
  for i in 0..<samples.length() {
    out.push(samples[i] * w[i])
  }
  out
}
