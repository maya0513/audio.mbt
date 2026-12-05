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
pub struct Adsr {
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
  mut attack_from : Double
}

///|
/// Create an idle envelope from parameters.
pub fn Envelope::new(params : Adsr) -> Envelope {
  {
    params,
    stage: AdsrStage::Idle,
    level: 0.0,
    elapsed: 0,
    release_from: 0.0,
    attack_from: 0.0,
  }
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
  self.attack_from = 0.0
  self.enter(AdsrStage::Attack)
}

///|
/// Start the attack stage from the current level: the ramp runs
/// from wherever the envelope is now to 1 over `attack_samples`.
/// Useful for legato retriggering without a click back to zero.
pub fn Envelope::trigger_from_current(self : Envelope) -> Unit {
  self.attack_from = self.level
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
        let t = self.elapsed.to_double() /
          self.params.attack_samples.to_double()
        self.level = self.attack_from + (1.0 - self.attack_from) * t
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

///|
/// Stages of an AR envelope.
#derive(Eq, Debug)
pub(all) enum ArStage {
  Idle
  Attack
  Release
}

///|
/// AR (attack-release) parameters, with stage lengths in
/// samples. Either stage may be zero (skipped instantly).
pub struct Ar {
  attack_samples : Int32
  release_samples : Int32
}

///|
/// Validate AR parameters.
pub fn Ar::new(
  attack_samples~ : Int32,
  release_samples~ : Int32,
) -> Ar raise EnvelopeError {
  if attack_samples < 0 {
    raise EnvelopeError::NegativeSamples(name="attack", value=attack_samples)
  }
  if release_samples < 0 {
    raise EnvelopeError::NegativeSamples(name="release", value=release_samples)
  }
  { attack_samples, release_samples, }
}

///|
/// A running AR envelope: attack to 1, then release to 0, with
/// no sustain stage. Triggering during the release restarts the
/// attack; `release` can also be called early from Attack.
pub struct ArEnvelope {
  params : Ar
  mut stage : ArStage
  mut level : Double
  mut elapsed : Int32
  mut attack_from : Double
  mut release_from : Double
}

///|
/// Create an idle AR envelope.
pub fn ArEnvelope::new(params : Ar) -> ArEnvelope {
  {
    params,
    stage: ArStage::Idle,
    level: 0.0,
    elapsed: 0,
    attack_from: 0.0,
    release_from: 0.0,
  }
}

///|
/// Current stage.
pub fn ArEnvelope::stage(self : ArEnvelope) -> ArStage {
  self.stage
}

///|
/// Current level.
pub fn ArEnvelope::level(self : ArEnvelope) -> Double {
  self.level
}

///|
/// Whether the envelope is idle.
pub fn ArEnvelope::is_idle(self : ArEnvelope) -> Bool {
  self.stage is ArStage::Idle
}

///|
fn ArEnvelope::enter(self : ArEnvelope, stage : ArStage) -> Unit {
  self.stage = stage
  self.elapsed = 0
}

///|
/// Start the attack from zero (absolute ramp to 1).
pub fn ArEnvelope::trigger(self : ArEnvelope) -> Unit {
  self.attack_from = 0.0
  self.enter(ArStage::Attack)
}

///|
/// Start the attack from the current level.
pub fn ArEnvelope::trigger_from_current(self : ArEnvelope) -> Unit {
  self.attack_from = self.level
  self.enter(ArStage::Attack)
}

///|
/// Enter the release stage from the current level. A no-op when
/// already idle.
pub fn ArEnvelope::release(self : ArEnvelope) -> Unit {
  if self.stage is ArStage::Idle {
    ()
  } else {
    self.release_from = self.level
    self.enter(ArStage::Release)
  }
}

///|
/// Advance by one sample and return the new level. The release
/// follows the attack automatically.
pub fn ArEnvelope::next_value(self : ArEnvelope) -> Double {
  match self.stage {
    Idle => self.level
    Attack => {
      if self.params.attack_samples == 0 {
        self.level = 1.0
        self.release_from = 1.0
        self.enter(ArStage::Release)
      } else {
        self.elapsed = self.elapsed + 1
        let t = self.elapsed.to_double() /
          self.params.attack_samples.to_double()
        self.level = self.attack_from + (1.0 - self.attack_from) * t
        if self.elapsed >= self.params.attack_samples {
          self.level = 1.0
          self.release_from = 1.0
          self.enter(ArStage::Release)
        }
      }
      self.level
    }
    Release => {
      if self.params.release_samples == 0 {
        self.level = 0.0
        self.enter(ArStage::Idle)
      } else {
        self.elapsed = self.elapsed + 1
        let t = self.elapsed.to_double() /
          self.params.release_samples.to_double()
        self.level = self.release_from * (1.0 - t)
        if self.elapsed >= self.params.release_samples {
          self.level = 0.0
          self.enter(ArStage::Idle)
        }
      }
      self.level
    }
  }
}

///|
/// Stages of an ASR envelope.
#derive(Eq, Debug)
pub(all) enum AsrStage {
  Idle
  Attack
  Sustain
  Release
}

///|
/// ASR (attack-sustain-release) parameters: like ADSR without
/// the decay stage.
pub struct Asr {
  attack_samples : Int32
  sustain_level : Double
  release_samples : Int32
}

///|
/// Validate ASR parameters.
pub fn Asr::new(
  attack_samples~ : Int32,
  sustain_level~ : Double,
  release_samples~ : Int32,
) -> Asr raise EnvelopeError {
  if attack_samples < 0 {
    raise EnvelopeError::NegativeSamples(name="attack", value=attack_samples)
  }
  if release_samples < 0 {
    raise EnvelopeError::NegativeSamples(name="release", value=release_samples)
  }
  if sustain_level < 0.0 || sustain_level > 1.0 {
    raise EnvelopeError::InvalidSustain(sustain_level)
  }
  { attack_samples, sustain_level, release_samples, }
}

///|
/// A running ASR envelope: the attack ramps to the sustain
/// level, the envelope holds there until `release`, and then
/// falls to zero. (Unlike ADSR there is no peak-and-decay.)
pub struct AsrEnvelope {
  params : Asr
  mut stage : AsrStage
  mut level : Double
  mut elapsed : Int32
  mut attack_from : Double
  mut release_from : Double
}

///|
/// Create an idle ASR envelope.
pub fn AsrEnvelope::new(params : Asr) -> AsrEnvelope {
  {
    params,
    stage: AsrStage::Idle,
    level: 0.0,
    elapsed: 0,
    attack_from: 0.0,
    release_from: 0.0,
  }
}

///|
/// Current stage.
pub fn AsrEnvelope::stage(self : AsrEnvelope) -> AsrStage {
  self.stage
}

///|
/// Current level.
pub fn AsrEnvelope::level(self : AsrEnvelope) -> Double {
  self.level
}

///|
/// Whether the envelope is idle.
pub fn AsrEnvelope::is_idle(self : AsrEnvelope) -> Bool {
  self.stage is AsrStage::Idle
}

///|
fn AsrEnvelope::enter(self : AsrEnvelope, stage : AsrStage) -> Unit {
  self.stage = stage
  self.elapsed = 0
}

///|
/// Start the attack from zero (absolute ramp to 1).
pub fn AsrEnvelope::trigger(self : AsrEnvelope) -> Unit {
  self.attack_from = 0.0
  self.enter(AsrStage::Attack)
}

///|
/// Start the attack from the current level.
pub fn AsrEnvelope::trigger_from_current(self : AsrEnvelope) -> Unit {
  self.attack_from = self.level
  self.enter(AsrStage::Attack)
}

///|
/// Enter the release stage from the current level. A no-op when
/// already idle.
pub fn AsrEnvelope::release(self : AsrEnvelope) -> Unit {
  if self.stage is AsrStage::Idle {
    ()
  } else {
    self.release_from = self.level
    self.enter(AsrStage::Release)
  }
}

///|
/// Advance by one sample and return the new level.
pub fn AsrEnvelope::next_value(self : AsrEnvelope) -> Double {
  match self.stage {
    Idle => self.level
    Attack => {
      if self.params.attack_samples == 0 {
        self.level = self.params.sustain_level
        self.enter(AsrStage::Sustain)
      } else {
        self.elapsed = self.elapsed + 1
        let t = self.elapsed.to_double() /
          self.params.attack_samples.to_double()
        self.level = self.attack_from +
          (self.params.sustain_level - self.attack_from) * t
        if self.elapsed >= self.params.attack_samples {
          self.level = self.params.sustain_level
          self.enter(AsrStage::Sustain)
        }
      }
      self.level
    }
    Sustain => self.level
    Release => {
      if self.params.release_samples == 0 {
        self.level = 0.0
        self.enter(AsrStage::Idle)
      } else {
        self.elapsed = self.elapsed + 1
        let t = self.elapsed.to_double() /
          self.params.release_samples.to_double()
        self.level = self.release_from * (1.0 - t)
        if self.elapsed >= self.params.release_samples {
          self.level = 0.0
          self.enter(AsrStage::Idle)
        }
      }
      self.level
    }
  }
}
