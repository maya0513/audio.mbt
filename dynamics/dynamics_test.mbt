///|
test "peak detector attack and release" {
  // Instant attack, slow release.
  let det = try
    @dynamics.LevelDetector::new(
      mode=@dynamics.DetectorMode::Peak,
      attack_samples=0,
      release_samples=100,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(det.mode(), @dynamics.DetectorMode::Peak)
  assert_true(det.process(0.8) == 0.8)
  assert_true(det.level() == 0.8)
  // Release decays geometrically toward the new (lower) level.
  let after = det.process(0.0)
  assert_true(after < 0.8 && after > 0.79)
  det.reset()
  assert_true(det.level() == 0.0)
  // Negative samples are measured by absolute value.
  assert_true(det.process(-0.5) == 0.5)
  // process_block returns the final level.
  let det2 = try
    @dynamics.LevelDetector::new(
      mode=@dynamics.DetectorMode::Peak,
      attack_samples=0,
      release_samples=0,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(det2.process_block([0.1, -0.9, 0.2]) == 0.2)
}

///|
test "rms detector settles on the rms value" {
  let det = try
    @dynamics.LevelDetector::new(
      mode=@dynamics.DetectorMode::Rms,
      attack_samples=0,
      release_samples=0,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  // Instant smoothing: each sample reports its own magnitude.
  assert_true(det.process(0.5) == 0.5)
  assert_true(det.process(-0.25) == 0.25)
  // With smoothing, a constant 0.6 signal settles to 0.6.
  let det2 = try
    @dynamics.LevelDetector::new(
      mode=@dynamics.DetectorMode::Rms,
      attack_samples=50,
      release_samples=50,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let level = det2.process_block(Array::make(2000, 0.6))
  assert_true(level.is_close(0.6, absolute_tolerance=0.000001))
  // A sine settles near its RMS value, 1/sqrt(2).
  let det3 = try
    @dynamics.LevelDetector::new(
      mode=@dynamics.DetectorMode::Rms,
      attack_samples=200,
      release_samples=200,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let mut last = 0.0
  for i in 0..<20000 {
    last = det3.process(
      @math.sin(2.0 * @math.PI * 440.0 * i.to_double() / 48000.0),
    )
  }
  assert_true(last.is_close(0.7071067811865476, absolute_tolerance=0.03))
}

///|
test "detector validation" {
  try
    @dynamics.LevelDetector::new(
      mode=@dynamics.DetectorMode::Peak,
      attack_samples=-1,
      release_samples=10,
    )
  catch {
    @dynamics.DynamicsError::NegativeSamples(name~, value~) => {
      @debug.assert_eq(name, "attack")
      @debug.assert_eq(value, -1)
    }
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
  try
    @dynamics.LevelDetector::new(
      mode=@dynamics.DetectorMode::Rms,
      attack_samples=10,
      release_samples=-2,
    )
  catch {
    @dynamics.DynamicsError::NegativeSamples(name~, value~) => {
      @debug.assert_eq(name, "release")
      @debug.assert_eq(value, -2)
    }
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NegativeSamples")
  }
}

///|
fn gr_at(level : Double, knee : Double) -> Double raise {
  try
    @dynamics.gain_reduction_db(
      level_db=level,
      threshold_db=-20.0,
      ratio=2.0,
      knee_db=knee,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
}

///|
test "gain reduction curve" {
  let gr = gr_at
  // Below threshold: no reduction.
  assert_true(gr(-30.0, 0.0) == 0.0)
  assert_true(gr(-30.0, 6.0) == 0.0)
  // Hard knee above threshold: -(over) * (1 - 1/ratio).
  assert_true(gr(-10.0, 0.0) == -5.0)
  assert_true(gr(0.0, 0.0) == -10.0)
  // Soft knee agrees with the hard branches at its edges.
  assert_true(gr(-23.0, 6.0).is_close(0.0, absolute_tolerance=0.000000001))
  assert_true(gr(-17.0, 6.0).is_close(-1.5, absolute_tolerance=0.000000001))
  // Inside the knee the curve is the quadratic
  // (1/ratio - 1) * (over + knee/2)^2 / (2 * knee). With
  // threshold -20, ratio 2 and knee 6: at the threshold
  // (over = 0) that is -0.5 * 9 / 12 = -0.375 exactly, and
  // at over = -1.5 / +1.5 it is -0.09375 / -0.84375. A
  // linear interpolation would give different values, so
  // these pin the curvature, not just the range.
  assert_true(gr(-20.0, 6.0).is_close(-0.375, absolute_tolerance=0.000000001))
  assert_true(gr(-21.5, 6.0).is_close(-0.09375, absolute_tolerance=0.000000001))
  assert_true(gr(-18.5, 6.0).is_close(-0.84375, absolute_tolerance=0.000000001))
  // Ratio 1 never reduces.
  let unity = try
    @dynamics.gain_reduction_db(
      level_db=0.0,
      threshold_db=-20.0,
      ratio=1.0,
      knee_db=0.0,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(unity == 0.0)
}

///|
test "gain reduction validation" {
  try
    @dynamics.gain_reduction_db(
      level_db=0.0,
      threshold_db=-20.0,
      ratio=0.5,
      knee_db=0.0,
    )
  catch {
    @dynamics.DynamicsError::InvalidRatio(r) => assert_true(r == 0.5)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidRatio")
  }
  try
    @dynamics.gain_reduction_db(
      level_db=0.0,
      threshold_db=-20.0,
      ratio=2.0,
      knee_db=-1.0,
    )
  catch {
    @dynamics.DynamicsError::InvalidKnee(k) => assert_true(k == -1.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidKnee")
  }
}

///|
test "bench level detector peak process_block 4096" (b : @bench.T) {
  let det = try
    @dynamics.LevelDetector::new(
      mode=@dynamics.DetectorMode::Peak,
      attack_samples=10,
      release_samples=100,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let input : Array[Double] = Array::make(4096, 0.5)
  b.bench(fn() { b.keep(det.process_block(input)) })
}

///|
test "bench level detector rms process_block 4096" (b : @bench.T) {
  let det = try
    @dynamics.LevelDetector::new(
      mode=@dynamics.DetectorMode::Rms,
      attack_samples=10,
      release_samples=100,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let input : Array[Double] = Array::make(4096, 0.5)
  b.bench(fn() { b.keep(det.process_block(input)) })
}
