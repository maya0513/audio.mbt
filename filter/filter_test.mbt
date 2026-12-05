///|
test "design validation" {
  try @filter.lowpass_coeffs(cutoff=1000.0, sample_rate=0, q=0.707) catch {
    @filter.FilterError::InvalidSampleRate(r) => @debug.assert_eq(r, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSampleRate")
  }
  try @filter.lowpass_coeffs(cutoff=0.0, sample_rate=48000, q=0.707) catch {
    @filter.FilterError::InvalidFrequency(f) => assert_true(f == 0.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrequency")
  }
  try
    @filter.highpass_coeffs(cutoff=24000.0, sample_rate=48000, q=0.707)
  catch {
    @filter.FilterError::InvalidFrequency(f) => assert_true(f == 24000.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrequency")
  }
  try @filter.highpass_coeffs(cutoff=1000.0, sample_rate=48000, q=0.0) catch {
    @filter.FilterError::InvalidQ(q) => assert_true(q == 0.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidQ")
  }
}

///|
test "lowpass passes dc and blocks nyquist-ish" {
  let coeffs = try
    @filter.lowpass_coeffs(
      cutoff=1000.0,
      sample_rate=48000,
      q=0.7071067811865476,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let filt = @filter.Biquad::new(coeffs)
  @debug.assert_eq(filt.coeffs(), coeffs)
  let out = filt.process_block(Array::make(2000, 1.0))
  // A low-pass with unity DC gain settles to the input level.
  assert_true(out[1999].is_close(1.0, absolute_tolerance=0.000001))
  let filt2 = @filter.Biquad::new(coeffs)
  let mut last = 0.0
  for i in 0..<2000 {
    last = filt2.process(if i % 2 == 0 { 1.0 } else { -1.0 })
  }
  assert_true(last.abs() < 0.01)
}

///|
test "highpass blocks dc" {
  let coeffs = try
    @filter.highpass_coeffs(
      cutoff=1000.0,
      sample_rate=48000,
      q=0.7071067811865476,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let filt = @filter.Biquad::new(coeffs)
  let out = filt.process_block(Array::make(2000, 1.0))
  assert_true(out[1999].is_close(0.0, absolute_tolerance=0.000001))
}

///|
test "reset restores initial response" {
  let coeffs = try
    @filter.lowpass_coeffs(
      cutoff=500.0,
      sample_rate=48000,
      q=0.7071067811865476,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let filt = @filter.Biquad::new(coeffs)
  let first = filt.process_block([1.0, 0.0, 0.0, 0.0])
  ignore(filt.process_block([0.5, 0.5, 0.5]))
  filt.reset()
  @debug.assert_eq(filt.process_block([1.0, 0.0, 0.0, 0.0]), first)
  @debug.assert_eq(filt.process_block([]), [])
}

///|
test "bench biquad process_block 4096" (b : @bench.T) {
  let coeffs = try
    @filter.lowpass_coeffs(
      cutoff=1000.0,
      sample_rate=48000,
      q=0.7071067811865476,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let filt = @filter.Biquad::new(coeffs)
  let input : Array[Double] = Array::make(4096, 0.5)
  b.bench(fn() { b.keep(filt.process_block(input)) })
}

///|
test "lowpass and highpass coefficients exact values at q 1" {
  // Hand-computed from the RBJ formulae for f = 1000 Hz,
  // fs = 48000 Hz, Q = 1 (w0 = pi/24, alpha = sin(w0)/2).
  let lp = try
    @filter.lowpass_coeffs(cutoff=1000.0, sample_rate=48000, q=1.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(
    lp.b0.is_close(0.004015505022857752, absolute_tolerance=0.000000000001),
  )
  assert_true(
    lp.b1.is_close(0.008031010045715504, absolute_tolerance=0.000000000001),
  )
  assert_true(
    lp.b2.is_close(0.004015505022857752, absolute_tolerance=0.000000000001),
  )
  assert_true(
    lp.a1.is_close(-1.8614084445321082, absolute_tolerance=0.000000000001),
  )
  assert_true(
    lp.a2.is_close(0.8774704646235392, absolute_tolerance=0.000000000001),
  )
  let hp = try
    @filter.highpass_coeffs(cutoff=1000.0, sample_rate=48000, q=1.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(
    hp.b0.is_close(0.934719727288912, absolute_tolerance=0.000000000001),
  )
  assert_true(
    hp.b1.is_close(-1.869439454577824, absolute_tolerance=0.000000000001),
  )
  assert_true(
    hp.b2.is_close(0.934719727288912, absolute_tolerance=0.000000000001),
  )
  assert_true(
    hp.a1.is_close(-1.8614084445321082, absolute_tolerance=0.000000000001),
  )
  assert_true(
    hp.a2.is_close(0.8774704646235392, absolute_tolerance=0.000000000001),
  )
}

///|
fn check_coeffs(
  c : @filter.BiquadCoeffs,
  b0 : Double,
  b1 : Double,
  b2 : Double,
  a1 : Double,
  a2 : Double,
) -> Unit raise {
  let tol = 0.000000000001
  assert_true(c.b0.is_close(b0, absolute_tolerance=tol))
  assert_true(c.b1.is_close(b1, absolute_tolerance=tol))
  assert_true(c.b2.is_close(b2, absolute_tolerance=tol))
  assert_true(c.a1.is_close(a1, absolute_tolerance=tol))
  assert_true(c.a2.is_close(a2, absolute_tolerance=tol))
}

///|
test "rbj family coefficients exact values" {
  // Hand-computed from the RBJ Audio EQ Cookbook formulae for
  // f = 1000 Hz, fs = 48000 Hz (w0 = pi/24), independently of
  // the implementation. Q = 1 unless noted; the peaking and
  // shelf designs use +6 dB (A = 10^(6/40)).
  let notch = try
    @filter.notch_coeffs(cutoff=1000.0, sample_rate=48000, q=1.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  check_coeffs(
    notch, 0.9387352323117696, -1.8614084445321082, 0.9387352323117696, -1.8614084445321082,
    0.8774704646235392,
  )
  let allpass = try
    @filter.allpass_coeffs(cutoff=1000.0, sample_rate=48000, q=1.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  check_coeffs(
    allpass, 0.8774704646235392, -1.8614084445321082, 1.0, -1.8614084445321082, 0.8774704646235392,
  )
  // The two band-pass designs coincide at Q = 1 (where
  // alpha = sin(w0)/2), so they are pinned at Q = 2, where
  // the peak design's b0 = alpha/a0 and the skirt design's
  // b0 = (sin(w0)/2)/a0 differ by a factor of two.
  let bp_peak = try
    @filter.bandpass_peak_coeffs(cutoff=1000.0, sample_rate=48000, q=2.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  check_coeffs(
    bp_peak, 0.031600378776413744, 0.0, -0.031600378776413744, -1.920229656436938,
    0.9367992424471726,
  )
  let bp_skirt = try
    @filter.bandpass_skirt_coeffs(cutoff=1000.0, sample_rate=48000, q=2.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  check_coeffs(
    bp_skirt, 0.06320075755282749, 0.0, -0.06320075755282749, -1.920229656436938,
    0.9367992424471726,
  )
  let peaking = try
    @filter.peaking_coeffs(cutoff=1000.0, sample_rate=48000, q=1.0, gain_db=6.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  check_coeffs(
    peaking, 1.043953086990335, -1.8953207239365961, 0.8677222847598566, -1.8953207239365961,
    0.9116753717501915,
  )
  let lowshelf = try
    @filter.lowshelf_coeffs(
      cutoff=1000.0,
      sample_rate=48000,
      q=1.0,
      gain_db=6.0,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  check_coeffs(
    lowshelf, 1.0243599982147316, -1.8785520979882644, 0.8771300925636172, -1.8842729798075943,
    0.8957692089590193,
  )
  let highshelf = try
    @filter.highshelf_coeffs(
      cutoff=1000.0,
      sample_rate=48000,
      q=1.0,
      gain_db=6.0,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  check_coeffs(
    highshelf, 1.9478135796460714, -3.6702124978293997, 1.7447914294391973, -1.8338788133685717,
    0.85627132462444,
  )
}

///|
test "biquad process uses the previous input sample for b1" {
  // Hand-computed: y[n] = 0.5 x[n] + 0.25 x[n-1] + 0.5 y[n-1]
  // for x = [1, 2, 4] gives y = [0.5, 1.5, 3.25].
  let coeffs : @filter.BiquadCoeffs = {
    b0: 0.5,
    b1: 0.25,
    b2: 0.0,
    a1: -0.5,
    a2: 0.0,
  }
  let filt = @filter.Biquad::new(coeffs)
  assert_true(filt.process(1.0) == 0.5)
  assert_true(filt.process(2.0) == 1.5)
  assert_true(filt.process(4.0) == 3.25)
}

///|
fn steady_amplitude(
  coeffs : @filter.BiquadCoeffs,
  freq : Double,
  sample_rate : Int32,
) -> Double {
  let filt = @filter.Biquad::new(coeffs)
  let n = 4800
  let mut amp = 0.0
  for i in 0..<n {
    let x = @math.sin(
      2.0 * @math.PI * freq * i.to_double() / sample_rate.to_double(),
    )
    let y = filt.process(x)
    if i >= n - 1200 && y.abs() > amp {
      amp = y.abs()
    }
  }
  amp
}

///|
test "rbj family frequency responses" {
  let sr = 48000
  let q = 0.7071067811865476
  // Notch: kills the centre frequency, passes DC.
  let notch = try
    @filter.notch_coeffs(cutoff=1000.0, sample_rate=sr, q=2.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(steady_amplitude(notch, 1000.0, sr) < 0.001)
  let dc = @filter.Biquad::new(notch).process_block(Array::make(2000, 1.0))
  assert_true(dc[1999].is_close(1.0, absolute_tolerance=0.000001))
  // All-pass: magnitude 1 everywhere.
  let ap = try @filter.allpass_coeffs(cutoff=1000.0, sample_rate=sr, q~) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(
    steady_amplitude(ap, 1000.0, sr).is_close(1.0, absolute_tolerance=0.01),
  )
  assert_true(
    steady_amplitude(ap, 100.0, sr).is_close(1.0, absolute_tolerance=0.01),
  )
  // Band-pass (peak): unity gain at the centre, zero at DC.
  let bp = try
    @filter.bandpass_peak_coeffs(cutoff=1000.0, sample_rate=sr, q=2.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(
    steady_amplitude(bp, 1000.0, sr).is_close(1.0, absolute_tolerance=0.01),
  )
  let bdc = @filter.Biquad::new(bp).process_block(Array::make(2000, 1.0))
  assert_true(bdc[1999].abs() < 0.001)
  // Band-pass (skirt): gain at the centre equals q.
  let bs = try
    @filter.bandpass_skirt_coeffs(cutoff=1000.0, sample_rate=sr, q=2.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(
    steady_amplitude(bs, 1000.0, sr).is_close(2.0, absolute_tolerance=0.02),
  )
  // Peaking at 0 dB is the identity, coefficient for coefficient.
  let pk0 = try
    @filter.peaking_coeffs(cutoff=1000.0, sample_rate=sr, q=1.0, gain_db=0.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(pk0.b0.is_close(1.0))
  assert_true(pk0.b1.is_close(pk0.a1))
  assert_true(pk0.b2.is_close(pk0.a2))
  // Peaking +6 dB boosts the centre by about 2x.
  let pk6 = try
    @filter.peaking_coeffs(cutoff=1000.0, sample_rate=sr, q=1.0, gain_db=6.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(
    steady_amplitude(pk6, 1000.0, sr).is_close(
      1.9952623149688795,
      absolute_tolerance=0.02,
    ),
  )
  // Shelves at 0 dB are the identity too.
  let ls0 = try
    @filter.lowshelf_coeffs(cutoff=1000.0, sample_rate=sr, q~, gain_db=0.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(ls0.b0.is_close(1.0))
  assert_true(ls0.b1.is_close(ls0.a1))
  let hs0 = try
    @filter.highshelf_coeffs(cutoff=1000.0, sample_rate=sr, q~, gain_db=0.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(hs0.b0.is_close(1.0))
  assert_true(hs0.b1.is_close(hs0.a1))
  // A +6 dB low shelf doubles low-frequency gain, keeps Nyquist-side gain 1.
  let ls6 = try
    @filter.lowshelf_coeffs(cutoff=1000.0, sample_rate=sr, q~, gain_db=6.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let ldc = @filter.Biquad::new(ls6).process_block(Array::make(4000, 1.0))
  assert_true(ldc[3999].is_close(1.9952623149688795, absolute_tolerance=0.001))
  assert_true(
    steady_amplitude(ls6, 10000.0, sr).is_close(1.0, absolute_tolerance=0.05),
  )
  // Validation is shared with the existing designs.
  try @filter.notch_coeffs(cutoff=-5.0, sample_rate=sr, q=1.0) catch {
    @filter.FilterError::InvalidFrequency(_) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrequency")
  }
}

///|
test "svf outputs and identity" {
  let svf = try
    @filter.Svf::new(cutoff=1000.0, sample_rate=48000, q=2.0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  // x = low + k * band + high holds exactly at every step.
  let mut x = 0.3
  for _ in 0..<200 {
    let out = svf.process(x)
    let recomposed = out.low + 0.5 * out.band + out.high
    assert_true(recomposed.is_close(x, absolute_tolerance=0.000000001))
    x = -x * 0.9
  }
  // DC settles into the low output.
  let svf2 = try
    @filter.Svf::new(cutoff=1000.0, sample_rate=48000, q=0.7071067811865476)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let (low, band, high) = svf2.process_block(Array::make(4000, 1.0))
  assert_true(low[3999].is_close(1.0, absolute_tolerance=0.000001))
  assert_true(band[3999].abs() < 0.000001)
  assert_true(high[3999].abs() < 0.000001)
  // Reset restores the initial state exactly.
  svf2.reset()
  let out = svf2.process(1.0)
  let fresh = try
    @filter.Svf::new(cutoff=1000.0, sample_rate=48000, q=0.7071067811865476)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(out, fresh.process(1.0))
  try @filter.Svf::new(cutoff=1000.0, sample_rate=48000, q=0.0) catch {
    @filter.FilterError::InvalidQ(_) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidQ")
  }
}

///|
test "one pole lowpass and dc blocker" {
  let lp = try
    @filter.OnePoleLowpass::new(cutoff=1000.0, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let out = lp.process_block(Array::make(4000, 1.0))
  assert_true(out[3999].is_close(1.0, absolute_tolerance=0.000001))
  assert_true(lp.value() == out[3999])
  // The step response is monotonic.
  for i in 1..<4000 {
    assert_true(out[i] >= out[i - 1])
  }
  lp.reset()
  assert_true(lp.value() == 0.0)
  assert_true(lp.process(0.0) == 0.0)
  // A sine far above the cutoff is heavily attenuated.
  let lp2 = try
    @filter.OnePoleLowpass::new(cutoff=100.0, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let mut amp = 0.0
  for i in 0..<4800 {
    let y = lp2.process(
      @math.sin(2.0 * @math.PI * 10000.0 * i.to_double() / 48000.0),
    )
    if i >= 3600 && y.abs() > amp {
      amp = y.abs()
    }
  }
  assert_true(amp < 0.02)
  // DC blocker: constant input decays to zero...
  let dc = try @filter.DcBlocker::new(cutoff=100.0, sample_rate=48000) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let blocked = dc.process_block(Array::make(8000, 1.0))
  assert_true(blocked[7999].abs() < 0.0001)
  // ...while a mid-frequency sine passes almost unchanged.
  let dc2 = try @filter.DcBlocker::new(cutoff=20.0, sample_rate=48000) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let mut amp2 = 0.0
  for i in 0..<4800 {
    let y = dc2.process(
      @math.sin(2.0 * @math.PI * 1000.0 * i.to_double() / 48000.0),
    )
    if i >= 3600 && y.abs() > amp2 {
      amp2 = y.abs()
    }
  }
  assert_true(amp2.is_close(1.0, absolute_tolerance=0.01))
  dc2.reset()
  assert_true(dc2.process(0.0) == 0.0)
  try @filter.OnePoleLowpass::new(cutoff=1000.0, sample_rate=-1) catch {
    @filter.FilterError::InvalidSampleRate(_) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSampleRate")
  }
  try @filter.DcBlocker::new(cutoff=0.0, sample_rate=48000) catch {
    @filter.FilterError::InvalidFrequency(_) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrequency")
  }
}

///|
test "bench svf process_block 4096" (b : @bench.T) {
  let filt = try
    @filter.Svf::new(cutoff=1000.0, sample_rate=48000, q=0.7071067811865476)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let input : Array[Double] = Array::make(4096, 0.5)
  b.bench(fn() { b.keep(filt.process_block(input)) })
}

///|
test "bench onepole process_block 4096" (b : @bench.T) {
  let filt = try
    @filter.OnePoleLowpass::new(cutoff=1000.0, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let input : Array[Double] = Array::make(4096, 0.5)
  b.bench(fn() { b.keep(filt.process_block(input)) })
}

///|
test "bench dcblocker process_block 4096" (b : @bench.T) {
  let filt = try @filter.DcBlocker::new(cutoff=20.0, sample_rate=48000) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let input : Array[Double] = Array::make(4096, 0.5)
  b.bench(fn() { b.keep(filt.process_block(input)) })
}
