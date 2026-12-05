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
  // PolyBLEP: the sample at the wrap discontinuity (phase 0)
  // is pulled to the step midpoint 0; the rest are naive.
  @debug.assert_eq(osc.render(4), [0.0, -0.5, 0.0, 0.5])
  assert_true(osc.phase() == 0.0)
  osc.reset()
  assert_true(osc.phase() == 0.0)
  assert_true(osc.next_sample() == 0.0)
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

///|
test "polyblep square cycle and naive fallback" {
  let osc = try
    @oscillator.Oscillator::new(
      @oscillator.Waveform::Square,
      frequency=12000.0,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  // Both discontinuities land on the midpoint; samples away
  // from the edges are the naive values.
  @debug.assert_eq(osc.render(4), [0.0, 1.0, 0.0, -1.0])
  // A zero-frequency oscillator has a zero phase step and
  // falls back to the naive waveform.
  let still = try
    @oscillator.Oscillator::new(
      @oscillator.Waveform::Square,
      frequency=0.0,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(still.render(3), [1.0, 1.0, 1.0])
  // Sine and triangle are continuous and uncorrected.
  let tri = try
    @oscillator.Oscillator::new(
      @oscillator.Waveform::Triangle,
      frequency=12000.0,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(tri.render(4), [-1.0, 0.0, 1.0, 0.0])
}

///|
test "pink and brown noise are deterministic and bounded" {
  let a = @oscillator.pink_noise(123U, 4096)
  let b = @oscillator.pink_noise(123U, 4096)
  @debug.assert_eq(a, b)
  let long = @oscillator.pink_noise(123U, 100000)
  let mut peak = 0.0
  for v in long {
    if v.abs() > peak {
      peak = v.abs()
    }
  }
  assert_true(peak < 1.0)
  let brown = @oscillator.brown_noise(123U, 100000)
  @debug.assert_eq(brown, @oscillator.brown_noise(123U, 100000))
  let mut bpeak = 0.0
  for v in brown {
    if v.abs() > bpeak {
      bpeak = v.abs()
    }
  }
  assert_true(bpeak < 1.0)
  @debug.assert_eq(@oscillator.pink_noise(1U, 0), [])
  @debug.assert_eq(@oscillator.brown_noise(1U, 0), [])
  // Pink and white sequences from one generator interleave on
  // the shared source but stay deterministic.
  let g1 = @oscillator.NoiseGenerator::new(5U)
  let g2 = @oscillator.NoiseGenerator::new(5U)
  for _ in 0..<100 {
    @debug.assert_eq(g1.next_pink_sample(), g2.next_pink_sample())
    @debug.assert_eq(g1.next_brown_sample(), g2.next_brown_sample())
  }
}

///|
test "table oscillator" {
  let table = [0.0, 1.0, 0.0, -1.0]
  let osc = try
    @oscillator.TableOscillator::new(
      table,
      frequency=12000.0,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(osc.phase_increment() == 0.25)
  // One table entry per sample: the table itself, repeated.
  @debug.assert_eq(osc.render(6), [0.0, 1.0, 0.0, -1.0, 0.0, 1.0])
  assert_true(osc.phase() == 0.5)
  osc.reset()
  assert_true(osc.phase() == 0.0)
  // Half the rate interpolates linearly between entries.
  let slow = try
    @oscillator.TableOscillator::new(table, frequency=6000.0, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(slow.render(8), [0.0, 0.5, 1.0, 0.5, 0.0, -0.5, -1.0, -0.5])
  @debug.assert_eq(slow.render(0), [])
  @debug.assert_eq(slow.render(-2), [])
}

///|
test "table oscillator validation" {
  try
    @oscillator.TableOscillator::new([], frequency=440.0, sample_rate=48000)
  catch {
    @oscillator.OscillatorError::EmptyTable => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected EmptyTable")
  }
  try
    @oscillator.TableOscillator::new([0.0], frequency=-1.0, sample_rate=48000)
  catch {
    @oscillator.OscillatorError::InvalidFrequency(f) => assert_true(f == -1.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrequency")
  }
  try
    @oscillator.TableOscillator::new([0.0], frequency=440.0, sample_rate=0)
  catch {
    @oscillator.OscillatorError::InvalidSampleRate(r) => @debug.assert_eq(r, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSampleRate")
  }
}

///|
test "polyblep corrects before the wrap too" {
  // dt = 5/48; the 10th sample sits at phase 0.9375, inside
  // the pre-wrap correction zone (t > 1 - dt).
  let osc = try
    @oscillator.Oscillator::new(
      @oscillator.Waveform::Sawtooth,
      frequency=5000.0,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let out = osc.render(10)
  // naive = 0.875; u = (0.9375 - 1) / (5/48) = -0.6;
  // blep = u^2 + 2u + 1 = 0.16; corrected = 0.875 - 0.16.
  assert_true(out[9].is_close(0.715, absolute_tolerance=1.0e-9))
}

///|
/// Total DFT power of `samples` in bins `lo..<hi`, computed
/// directly (Goertzel-style recurrence per bin).
fn band_energy(samples : Array[Double], lo : Int32, hi : Int32) -> Double {
  let n = samples.length()
  let mut total = 0.0
  for k in lo..<hi {
    let step = 2.0 * @math.PI * k.to_double() / n.to_double()
    let sr_step = @math.cos(step)
    let si_step = -@math.sin(step)
    let mut wr = 1.0
    let mut wi = 0.0
    let mut sr = 0.0
    let mut si = 0.0
    for x in samples {
      sr = sr + x * wr
      si = si + x * wi
      let nwr = wr * sr_step - wi * si_step
      wi = wr * si_step + wi * sr_step
      wr = nwr
    }
    total = total + sr * sr + si * si
  }
  total
}

///|
test "pink and brown noise spectral shape" {
  // Octave-band energies of seed-fixed sequences (16384
  // samples after a 4096-sample warm-up, bands in DFT bins of
  // the 16384-point analysis). Pink noise has (by definition)
  // roughly equal energy in every octave; brown noise is
  // dominated by low frequencies (above the leaky
  // integrator's corner, each higher octave holds roughly
  // half the energy of the previous one); white noise energy
  // per octave grows with the bandwidth. A coefficient error
  // that coloured the pink filter toward white, or flattened
  // the brown integrator, would break these relations.
  // Measured with seed 123: pink bands within a factor 1.2,
  // brown strictly decreasing with a 5.6x first-to-last
  // ratio, white increasing about 9x first-to-last.
  let n = 16384
  let skip = 4096
  let collect = fn(
    next : (@oscillator.NoiseGenerator) -> Double,
  ) -> Array[Double] raise {
    let g = @oscillator.NoiseGenerator::new(123U)
    for _ in 0..<skip {
      ignore(next(g))
    }
    let out : Array[Double] = Array::make(n, 0.0)
    for i in 0..<n {
      out[i] = next(g)
    }
    out
  }
  let pink = collect(fn(g) { g.next_pink_sample() })
  let brown = collect(fn(g) { g.next_brown_sample() })
  let white = collect(fn(g) { g.next_sample() })
  let bands : Array[(Int32, Int32)] = [
    (64, 128),
    (128, 256),
    (256, 512),
    (512, 1024),
  ]
  let pink_e = bands.map(fn(band) { band_energy(pink, band.0, band.1) })
  let brown_e = bands.map(fn(band) { band_energy(brown, band.0, band.1) })
  let white_e = bands.map(fn(band) { band_energy(white, band.0, band.1) })
  // Pink: all octave bands within a factor of two.
  for e in pink_e {
    assert_true(e > pink_e[0] / 2.0 && e < pink_e[0] * 2.0)
  }
  // Brown: strictly decreasing, first band over 3x the last.
  for i in 1..<4 {
    assert_true(brown_e[i] < brown_e[i - 1])
  }
  assert_true(brown_e[0] > brown_e[3] * 3.0)
  // White (the measurement's control): increasing, last band
  // over 3x the first.
  for i in 1..<4 {
    assert_true(white_e[i] > white_e[i - 1])
  }
  assert_true(white_e[3] > white_e[0] * 3.0)
}
