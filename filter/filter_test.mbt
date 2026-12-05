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
