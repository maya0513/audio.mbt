///|
fn params() -> @envelope.Adsr raise {
  @envelope.Adsr::new(4, 2, 0.5, 2)
}

///|
test "adsr validation" {
  try @envelope.Adsr::new(-1, 0, 0.5, 0) catch {
    @envelope.EnvelopeError::NegativeSamples(name~, value~) => {
      assert_true(name == "attack")
      @debug.assert_eq(value, -1)
    }
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
  try @envelope.Adsr::new(0, -1, 0.5, 0) catch {
    @envelope.EnvelopeError::NegativeSamples(name~, ..) =>
      assert_true(name == "decay")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
  try @envelope.Adsr::new(0, 0, 0.5, -1) catch {
    @envelope.EnvelopeError::NegativeSamples(name~, ..) =>
      assert_true(name == "release")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
  try @envelope.Adsr::new(0, 0, 1.5, 0) catch {
    @envelope.EnvelopeError::InvalidSustain(v) => assert_true(v == 1.5)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSustain")
  }
  try @envelope.Adsr::new(0, 0, -0.5, 0) catch {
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
  let p = try @envelope.Adsr::new(0, 0, 0.25, 0) catch {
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
