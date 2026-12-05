///|
/// Errors raised by envelope construction.
pub(all) suberror EnvelopeError {
  NegativeSamples(name~ : String, value~ : Int32)
  InvalidSustain(Double)
}

///|
/// Stages of an ADSR envelope.
#derive(Eq, Debug)
pub(all) enum AdsrStage {
  Idle
  Attack
  Decay
  Sustain
  Release
}

///|
/// ADSR parameters, with stage lengths in samples. Attack, decay
/// and release may be zero (the stage is then skipped instantly);
/// sustain is a level in 0.0..=1.0.
pub(all) struct Adsr {
  attack_samples : Int32
  decay_samples : Int32
  sustain_level : Double
  release_samples : Int32
}

///|
/// Validate ADSR parameters.
pub fn Adsr::new(
  attack_samples~ : Int32,
  decay_samples~ : Int32,
  sustain_level~ : Double,
  release_samples~ : Int32,
) -> Adsr raise EnvelopeError {
  if attack_samples < 0 {
    raise EnvelopeError::NegativeSamples(name="attack", value=attack_samples)
  }
  if decay_samples < 0 {
    raise EnvelopeError::NegativeSamples(name="decay", value=decay_samples)
  }
  if release_samples < 0 {
    raise EnvelopeError::NegativeSamples(name="release", value=release_samples)
  }
  if sustain_level < 0.0 || sustain_level > 1.0 {
    raise EnvelopeError::InvalidSustain(sustain_level)
  }
  { attack_samples, decay_samples, sustain_level, release_samples, }
}

///|
/// A running ADSR envelope: a linear stage machine advanced one
/// sample at a time by `next_value`.
pub struct Envelope {
  params : Adsr
  mut stage : AdsrStage
  mut level : Double
  mut elapsed : Int32
  mut release_from : Double
}

///|
/// Create an idle envelope from parameters.
pub fn Envelope::new(params : Adsr) -> Envelope {
  { params, stage: AdsrStage::Idle, level: 0.0, elapsed: 0, release_from: 0.0, }
}

///|
/// Current stage.
pub fn Envelope::stage(self : Envelope) -> AdsrStage {
  self.stage
}

///|
/// Current level.
pub fn Envelope::level(self : Envelope) -> Double {
  self.level
}

///|
/// Whether the envelope is idle (silent and finished).
pub fn Envelope::is_idle(self : Envelope) -> Bool {
  self.stage is AdsrStage::Idle
}

///|
fn Envelope::enter(self : Envelope, stage : AdsrStage) -> Unit {
  self.stage = stage
  self.elapsed = 0
}

///|
/// Start (or restart) the attack stage. The attack ramp itself is
/// absolute (0 to 1 over `attack_samples`), regardless of the
/// level at trigger time.
pub fn Envelope::trigger(self : Envelope) -> Unit {
  self.enter(AdsrStage::Attack)
}

///|
/// Enter the release stage from the current level. A no-op when
/// already idle.
pub fn Envelope::release(self : Envelope) -> Unit {
  if self.stage is AdsrStage::Idle {
    ()
  } else {
    self.release_from = self.level
    self.enter(AdsrStage::Release)
  }
}

///|
/// Advance by one sample and return the new level.
pub fn Envelope::next_value(self : Envelope) -> Double {
  match self.stage {
    Idle => self.level
    Attack => {
      if self.params.attack_samples == 0 {
        self.level = 1.0
        self.enter(AdsrStage::Decay)
      } else {
        self.elapsed = self.elapsed + 1
        self.level = self.elapsed.to_double() /
          self.params.attack_samples.to_double()
        if self.elapsed >= self.params.attack_samples {
          self.level = 1.0
          self.enter(AdsrStage::Decay)
        }
      }
      self.level
    }
    Decay => {
      if self.params.decay_samples == 0 {
        self.level = self.params.sustain_level
        self.enter(AdsrStage::Sustain)
      } else {
        self.elapsed = self.elapsed + 1
        let t = self.elapsed.to_double() / self.params.decay_samples.to_double()
        self.level = 1.0 + (self.params.sustain_level - 1.0) * t
        if self.elapsed >= self.params.decay_samples {
          self.level = self.params.sustain_level
          self.enter(AdsrStage::Sustain)
        }
      }
      self.level
    }
    Sustain => self.level
    Release => {
      if self.params.release_samples == 0 {
        self.level = 0.0
        self.enter(AdsrStage::Idle)
      } else {
        self.elapsed = self.elapsed + 1
        let t = self.elapsed.to_double() /
          self.params.release_samples.to_double()
        self.level = self.release_from * (1.0 - t)
        if self.elapsed >= self.params.release_samples {
          self.level = 0.0
          self.enter(AdsrStage::Idle)
        }
      }
      self.level
    }
  }
}
