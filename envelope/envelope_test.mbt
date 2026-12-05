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
