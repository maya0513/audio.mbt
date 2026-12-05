///|
/// Errors raised by dynamics construction and gain computation.
/// This package provides detector and gain-computation building
/// blocks only: no presets, no automatic makeup gain, no
/// side-chain routing, no packaged compressor/limiter unit.
pub(all) suberror DynamicsError {
  NegativeSamples(name~ : String, value~ : Int32)
  InvalidRatio(Double)
  InvalidKnee(Double)
}

///|
/// What a `LevelDetector` measures.
#derive(Eq, Debug)
pub(all) enum DetectorMode {
  Peak
  Rms
}

///|
/// One-pole smoothing coefficient for a time constant expressed
/// in samples: 0 means "reach the target in one sample".
fn smooth_coeff(samples : Int32) -> Double {
  if samples <= 0 {
    0.0
  } else {
    @math.exp(-1.0 / samples.to_double())
  }
}

///|
/// A level detector with separate attack and release smoothing.
/// In `Peak` mode it tracks the smoothed absolute value; in
/// `Rms` mode it tracks the smoothed square and reports its
/// square root. The smoothing is a one-pole filter whose time
/// constant is the given number of samples.
pub struct LevelDetector {
  mode : DetectorMode
  attack : Double
  release : Double
  mut state : Double
}

///|
/// Create a level detector. `attack_samples` and
/// `release_samples` are one-pole time constants in samples
/// (0 = instant); negative values raise `DynamicsError`.
pub fn LevelDetector::new(
  mode~ : DetectorMode,
  attack_samples~ : Int32,
  release_samples~ : Int32,
) -> LevelDetector raise DynamicsError {
  if attack_samples < 0 {
    raise DynamicsError::NegativeSamples(name="attack", value=attack_samples)
  }
  if release_samples < 0 {
    raise DynamicsError::NegativeSamples(name="release", value=release_samples)
  }
  {
    mode,
    attack: smooth_coeff(attack_samples),
    release: smooth_coeff(release_samples),
    state: 0.0,
  }
}

///|
/// The detector mode.
pub fn LevelDetector::mode(self : LevelDetector) -> DetectorMode {
  self.mode
}

///|
/// Reset the measured level to zero.
pub fn LevelDetector::reset(self : LevelDetector) -> Unit {
  self.state = 0.0
}

///|
/// Current level, without advancing the detector.
pub fn LevelDetector::level(self : LevelDetector) -> Double {
  match self.mode {
    Peak => self.state
    Rms => self.state.sqrt()
  }
}

///|
/// Feed one sample and return the current level.
pub fn LevelDetector::process(self : LevelDetector, x : Double) -> Double {
  let target = match self.mode {
    Peak => x.abs()
    Rms => x * x
  }
  let coeff = if target > self.state { self.attack } else { self.release }
  self.state = coeff * self.state + (1.0 - coeff) * target
  self.level()
}

///|
/// Feed a block of samples and return the final level.
pub fn LevelDetector::process_block(
  self : LevelDetector,
  input : Array[Double],
) -> Double {
  // Specialized loop (same state arithmetic in the same order
  // as repeated `process`): `process_block` discards the
  // per-sample level, so only the final level is computed --
  // in Rms mode this also skips a `sqrt` per sample.
  let attack = self.attack
  let release = self.release
  let mut state = self.state
  match self.mode {
    Peak =>
      for x in input {
        let target = x.abs()
        let coeff = if target > state { attack } else { release }
        state = coeff * state + (1.0 - coeff) * target
      }
    Rms =>
      for x in input {
        let target = x * x
        let coeff = if target > state { attack } else { release }
        state = coeff * state + (1.0 - coeff) * target
      }
  }
  self.state = state
  self.level()
}

///|
/// The static gain-computer curve of a downward compressor:
/// given a detected level in dB, return the gain reduction in
/// dB (always <= 0) implied by `threshold_db~`, `ratio~` and a
/// soft knee of `knee_db~` dB. Above the knee the reduction is
/// `-(level - threshold) * (1 - 1 / ratio)`; inside the knee it
/// is interpolated quadratically, so the curve is smooth.
/// `ratio` must be >= 1 (1 = no reduction) and `knee_db` >= 0.
pub fn gain_reduction_db(
  level_db~ : Double,
  threshold_db~ : Double,
  ratio~ : Double,
  knee_db~ : Double,
) -> Double raise DynamicsError {
  if ratio < 1.0 {
    raise DynamicsError::InvalidRatio(ratio)
  }
  if knee_db < 0.0 {
    raise DynamicsError::InvalidKnee(knee_db)
  }
  let over = level_db - threshold_db
  if 2.0 * over <= -knee_db {
    0.0
  } else if 2.0 * over >= knee_db {
    -over * (1.0 - 1.0 / ratio)
  } else {
    (1.0 / ratio - 1.0) *
    (over + knee_db / 2.0) *
    (over + knee_db / 2.0) /
    (2.0 * knee_db)
  }
}
