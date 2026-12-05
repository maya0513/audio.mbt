///|
/// Errors raised by window generation.
pub(all) suberror WindowError {
  InvalidLength(Int32)
  IndexOutOfRange(index~ : Int32, length~ : Int32)
}

///|
/// Window shapes for spectral analysis and FIR design.
#derive(Eq, Debug)
pub(all) enum WindowKind {
  Rectangular
  Hann
  Hamming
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
