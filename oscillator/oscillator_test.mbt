///|
test "waveform_value" {
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Sine, 0.0) == 0.0,
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Sine, 0.25).is_close(1.0),
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Square, 0.25) == 1.0,
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Square, 0.75) == -1.0,
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Sawtooth, 0.0) == -1.0,
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Sawtooth, 0.5) == 0.0,
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Triangle, 0.0) == -1.0,
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Triangle, 0.25) == 0.0,
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Triangle, 0.5) == 1.0,
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Triangle, 0.75) == 0.0,
  )
  // Phases wrap.
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Sawtooth, 1.5) == 0.0,
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Square, -0.25) == -1.0,
  )
}

///|
test "oscillator construction validation" {
  try
    @oscillator.Oscillator::new(
      @oscillator.Waveform::Sine,
      frequency=-1.0,
      sample_rate=48000,
    )
  catch {
    @oscillator.OscillatorError::InvalidFrequency(f) => assert_true(f == -1.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrequency")
  }
  try
    @oscillator.Oscillator::new(
      @oscillator.Waveform::Sine,
      frequency=440.0,
      sample_rate=0,
    )
  catch {
    @oscillator.OscillatorError::InvalidSampleRate(r) => @debug.assert_eq(r, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSampleRate")
  }
}

///|
test "oscillator renders a cycle" {
  let osc = try
    @oscillator.Oscillator::new(
      @oscillator.Waveform::Sawtooth,
      frequency=12000.0,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(osc.phase_increment() == 0.25)
  @debug.assert_eq(osc.render(4), [-1.0, -0.5, 0.0, 0.5])
  assert_true(osc.phase() == 0.0)
  osc.reset()
  assert_true(osc.phase() == 0.0)
  assert_true(osc.next_sample() == -1.0)
}

///|
test "render with a non-positive count is empty and keeps the phase" {
  let osc = try
    @oscillator.Oscillator::new(
      @oscillator.Waveform::Sine,
      frequency=440.0,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(osc.render(0), [])
  @debug.assert_eq(osc.render(-3), [])
  assert_true(osc.phase() == 0.0)
}

///|
test "noise is deterministic and bounded" {
  let a = @oscillator.white_noise(42U, 100)
  let b = @oscillator.white_noise(42U, 100)
  @debug.assert_eq(a, b)
  for v in a {
    assert_true(v >= -1.0 && v < 1.0)
  }
  let c = @oscillator.white_noise(43U, 100)
  assert_true(a != c)
  let zero_seed = @oscillator.white_noise(0U, 4)
  @debug.assert_eq(zero_seed.length(), 4)
  for v in zero_seed {
    assert_true(v >= -1.0 && v < 1.0)
  }
  @debug.assert_eq(@oscillator.white_noise(1U, 0), [])
}

///|
test "bench oscillator sine render 4096" (b : @bench.T) {
  let osc = try
    @oscillator.Oscillator::new(
      @oscillator.Waveform::Sine,
      frequency=440.0,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  b.bench(fn() { b.keep(osc.render(4096)) })
}

///|
test "bench white noise render 4096" (b : @bench.T) {
  b.bench(fn() { b.keep(@oscillator.white_noise(1234U, 4096)) })
}

///|
test "square wave at exactly half phase is low" {
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Square, 0.5) == -1.0,
  )
  assert_true(
    @oscillator.waveform_value(@oscillator.Waveform::Square, 0.499999) == 1.0,
  )
}

///|
test "noise generator exact sequence for seed 42" {
  // First LCG state for seed 42 is 1083814273 (hand-computed from
  // state = state * 1664525 + 1013904223 in UInt32 arithmetic).
  let gen = @oscillator.NoiseGenerator::new(42U)
  assert_true(gen.next_sample() == 1083814273.0 / 4294967296.0 * 2.0 - 1.0)
}

///|
test "noise generator seed zero uses the remapped constant" {
  // Seed 0 is remapped to 0x9E3779B9; its first LCG state is
  // 1120982980 (hand-computed as above).
  let gen = @oscillator.NoiseGenerator::new(0U)
  assert_true(gen.next_sample() == 1120982980.0 / 4294967296.0 * 2.0 - 1.0)
}
