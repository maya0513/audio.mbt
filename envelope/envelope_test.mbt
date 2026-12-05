///|
fn params() -> @envelope.Adsr raise {
  @envelope.Adsr::new(
    attack_samples=4,
    decay_samples=2,
    sustain_level=0.5,
    release_samples=2,
  )
}

///|
test "adsr validation" {
  try
    @envelope.Adsr::new(
      attack_samples=-1,
      decay_samples=0,
      sustain_level=0.5,
      release_samples=0,
    )
  catch {
    @envelope.EnvelopeError::NegativeSamples(name~, value~) => {
      assert_true(name == "attack")
      @debug.assert_eq(value, -1)
    }
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
  try
    @envelope.Adsr::new(
      attack_samples=0,
      decay_samples=-1,
      sustain_level=0.5,
      release_samples=0,
    )
  catch {
    @envelope.EnvelopeError::NegativeSamples(name~, ..) =>
      assert_true(name == "decay")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
  try
    @envelope.Adsr::new(
      attack_samples=0,
      decay_samples=0,
      sustain_level=0.5,
      release_samples=-1,
    )
  catch {
    @envelope.EnvelopeError::NegativeSamples(name~, ..) =>
      assert_true(name == "release")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
  try
    @envelope.Adsr::new(
      attack_samples=0,
      decay_samples=0,
      sustain_level=1.5,
      release_samples=0,
    )
  catch {
    @envelope.EnvelopeError::InvalidSustain(v) => assert_true(v == 1.5)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSustain")
  }
  try
    @envelope.Adsr::new(
      attack_samples=0,
      decay_samples=0,
      sustain_level=-0.5,
      release_samples=0,
    )
  catch {
    @envelope.EnvelopeError::InvalidSustain(v) => assert_true(v == -0.5)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSustain")
  }
}

///|
test "envelope full cycle" {
  let env = @envelope.Envelope::new(params())
  assert_true(env.is_idle())
  assert_true(env.stage() is @envelope.AdsrStage::Idle)
  assert_true(env.next_value() == 0.0)
  env.release()
  assert_true(env.is_idle())
  env.trigger()
  assert_true(env.stage() is @envelope.AdsrStage::Attack)
  assert_true(env.next_value() == 0.25)
  assert_true(env.next_value() == 0.5)
  assert_true(env.next_value() == 0.75)
  assert_true(env.next_value() == 1.0)
  assert_true(env.stage() is @envelope.AdsrStage::Decay)
  assert_true(env.next_value() == 0.75)
  assert_true(env.next_value() == 0.5)
  assert_true(env.stage() is @envelope.AdsrStage::Sustain)
  assert_true(env.next_value() == 0.5)
  assert_true(env.level() == 0.5)
  env.release()
  assert_true(env.stage() is @envelope.AdsrStage::Release)
  assert_true(env.next_value() == 0.25)
  assert_true(env.next_value() == 0.0)
  assert_true(env.is_idle())
}

///|
test "envelope zero length stages" {
  let p = try
    @envelope.Adsr::new(
      attack_samples=0,
      decay_samples=0,
      sustain_level=0.25,
      release_samples=0,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let env = @envelope.Envelope::new(p)
  env.trigger()
  assert_true(env.next_value() == 1.0)
  assert_true(env.stage() is @envelope.AdsrStage::Decay)
  assert_true(env.next_value() == 0.25)
  assert_true(env.stage() is @envelope.AdsrStage::Sustain)
  env.release()
  assert_true(env.next_value() == 0.0)
  assert_true(env.is_idle())
}

///|
test "envelope retrigger" {
  let env = @envelope.Envelope::new(params())
  env.trigger()
  ignore(env.next_value())
  env.trigger()
  assert_true(env.stage() is @envelope.AdsrStage::Attack)
  assert_true(env.next_value() == 0.25)
}

///|
test "sustain level boundaries 0 and 1 are accepted" {
  let hi = try
    @envelope.Adsr::new(
      attack_samples=0,
      decay_samples=0,
      sustain_level=1.0,
      release_samples=0,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(hi.sustain_level == 1.0)
  let lo = try
    @envelope.Adsr::new(
      attack_samples=0,
      decay_samples=0,
      sustain_level=0.0,
      release_samples=0,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(lo.sustain_level == 0.0)
}

///|
test "release ramp descends linearly from the release level" {
  let p = try
    @envelope.Adsr::new(
      attack_samples=0,
      decay_samples=0,
      sustain_level=0.8,
      release_samples=4,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let env = @envelope.Envelope::new(p)
  env.trigger()
  assert_true(env.next_value().is_close(1.0))
  assert_true(env.next_value().is_close(0.8))
  env.release()
  let expected = [0.6, 0.4, 0.2, 0.0]
  for want in expected {
    let got = env.next_value()
    assert_true(got.is_close(want, absolute_tolerance=0.000000000001))
  }
  assert_true(env.is_idle())
}

///|
test "bench envelope attack+decay 4096 steps" (b : @bench.T) {
  let params = try
    @envelope.Adsr::new(
      attack_samples=2048,
      decay_samples=2048,
      sustain_level=0.5,
      release_samples=2048,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let env = @envelope.Envelope::new(params)
  b.bench(fn() {
    env.trigger()
    let mut acc = 0.0
    for _ in 0..<4096 {
      acc = acc + env.next_value()
    }
    b.keep(acc)
  })
}

///|
test "retrigger from current level" {
  let params = try
    @envelope.Adsr::new(
      attack_samples=10,
      decay_samples=10,
      sustain_level=0.5,
      release_samples=10,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let env = @envelope.Envelope::new(params)
  env.trigger()
  // Half-way up the attack the level is 0.5.
  let mut v = 0.0
  for _ in 0..<5 {
    v = env.next_value()
  }
  assert_true(v == 0.5)
  // Retriggering from the current level continues from 0.5
  // instead of dropping to zero: after 5 more samples it is at
  // 0.5 + 0.5 * 0.5 = 0.75.
  env.trigger_from_current()
  for _ in 0..<5 {
    v = env.next_value()
  }
  assert_true(v == 0.75)
  // The plain trigger still restarts from zero.
  env.trigger()
  assert_true(env.next_value() == 0.1)
}

///|
test "ar envelope runs attack then release" {
  let params = try
    @envelope.Ar::new(attack_samples=4, release_samples=2)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(params.attack_samples, 4)
  @debug.assert_eq(params.release_samples, 2)
  let env = @envelope.ArEnvelope::new(params)
  assert_true(env.is_idle())
  assert_true(env.next_value() == 0.0)
  env.trigger()
  @debug.assert_eq(env.stage(), @envelope.ArStage::Attack)
  @debug.assert_eq(env.next_value(), 0.25)
  @debug.assert_eq(env.next_value(), 0.5)
  // Early release from the current level (0.5 over 2 samples).
  env.release()
  @debug.assert_eq(env.stage(), @envelope.ArStage::Release)
  @debug.assert_eq(env.next_value(), 0.25)
  @debug.assert_eq(env.next_value(), 0.0)
  assert_true(env.is_idle())
  // Release while idle is a no-op.
  env.release()
  assert_true(env.is_idle())
  // Full cycle: attack completes into release automatically.
  env.trigger()
  @debug.assert_eq(env.next_value(), 0.25)
  @debug.assert_eq(env.next_value(), 0.5)
  @debug.assert_eq(env.next_value(), 0.75)
  @debug.assert_eq(env.next_value(), 1.0)
  @debug.assert_eq(env.stage(), @envelope.ArStage::Release)
  @debug.assert_eq(env.next_value(), 0.5)
  @debug.assert_eq(env.next_value(), 0.0)
  assert_true(env.is_idle())
  // Retrigger from current level mid-release. The level at
  // the retrigger is exactly 0.25 (attack reached 0.5, one
  // release step of 2 halved it), and the new attack ramps
  // 0.25 -> 1 over 4 samples: 0.25 + 0.75 * (k/4).
  env.trigger()
  ignore(env.next_value())
  ignore(env.next_value())
  env.release()
  ignore(env.next_value())
  let before = env.level()
  @debug.assert_eq(before, 0.25)
  env.trigger_from_current()
  @debug.assert_eq(env.next_value(), 0.4375)
  @debug.assert_eq(env.next_value(), 0.625)
}

///|
test "ar envelope zero length stages" {
  let params = try
    @envelope.Ar::new(attack_samples=0, release_samples=0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let env = @envelope.ArEnvelope::new(params)
  env.trigger()
  @debug.assert_eq(env.next_value(), 1.0)
  @debug.assert_eq(env.next_value(), 0.0)
  assert_true(env.is_idle())
}

///|
test "ar validation" {
  try @envelope.Ar::new(attack_samples=-1, release_samples=0) catch {
    @envelope.EnvelopeError::NegativeSamples(name~, value~) => {
      @debug.assert_eq(name, "attack")
      @debug.assert_eq(value, -1)
    }
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
  try @envelope.Ar::new(attack_samples=0, release_samples=-3) catch {
    @envelope.EnvelopeError::NegativeSamples(name~, ..) =>
      @debug.assert_eq(name, "release")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
}

///|
test "asr envelope" {
  let params = try
    @envelope.Asr::new(attack_samples=4, sustain_level=0.6, release_samples=2)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(params.attack_samples, 4)
  @debug.assert_eq(params.sustain_level, 0.6)
  @debug.assert_eq(params.release_samples, 2)
  let env = @envelope.AsrEnvelope::new(params)
  assert_true(env.is_idle())
  assert_true(env.next_value() == 0.0)
  env.trigger()
  // Attack ramps 0 -> 0.6 in 4 steps.
  assert_true(env.next_value().is_close(0.15))
  assert_true(env.next_value().is_close(0.3))
  assert_true(env.next_value().is_close(0.45))
  assert_true(env.next_value().is_close(0.6))
  @debug.assert_eq(env.stage(), @envelope.AsrStage::Sustain)
  assert_true(env.next_value() == 0.6)
  env.release()
  assert_true(env.next_value().is_close(0.3))
  assert_true(env.next_value() == 0.0)
  assert_true(env.is_idle())
  env.release()
  assert_true(env.is_idle())
  // Retrigger from current level. One attack step reaches
  // 0.6 * 1/4 = 0.15; the retriggered attack ramps
  // 0.15 -> 0.6 over 4 samples: 0.15 + 0.45 * (k/4), so the
  // next two values are exactly 0.2625 and 0.375.
  env.trigger()
  ignore(env.next_value())
  let before = env.level()
  assert_true(before.is_close(0.15, absolute_tolerance=1.0e-12))
  env.trigger_from_current()
  assert_true(env.next_value().is_close(0.2625, absolute_tolerance=1.0e-12))
  assert_true(env.next_value().is_close(0.375, absolute_tolerance=1.0e-12))
}

///|
test "asr envelope zero attack and release" {
  let params = try
    @envelope.Asr::new(attack_samples=0, sustain_level=0.5, release_samples=0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let env = @envelope.AsrEnvelope::new(params)
  env.trigger()
  assert_true(env.next_value() == 0.5)
  @debug.assert_eq(env.stage(), @envelope.AsrStage::Sustain)
  env.release()
  assert_true(env.next_value() == 0.0)
  assert_true(env.is_idle())
}

///|
test "asr validation" {
  try
    @envelope.Asr::new(attack_samples=-1, sustain_level=0.5, release_samples=0)
  catch {
    @envelope.EnvelopeError::NegativeSamples(name~, ..) =>
      @debug.assert_eq(name, "attack")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
  try
    @envelope.Asr::new(attack_samples=0, sustain_level=0.5, release_samples=-1)
  catch {
    @envelope.EnvelopeError::NegativeSamples(name~, ..) =>
      @debug.assert_eq(name, "release")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
  try
    @envelope.Asr::new(attack_samples=0, sustain_level=1.5, release_samples=0)
  catch {
    @envelope.EnvelopeError::InvalidSustain(v) => assert_true(v == 1.5)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSustain")
  }
}
