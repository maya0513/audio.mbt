///|
test "design validation" {
  try @filter.lowpass_coeffs(1000.0, 0, 0.707) catch {
    @filter.FilterError::InvalidSampleRate(r) => @debug.assert_eq(r, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSampleRate")
  }
  try @filter.lowpass_coeffs(0.0, 48000, 0.707) catch {
    @filter.FilterError::InvalidFrequency(f) => assert_true(f == 0.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrequency")
  }
  try @filter.highpass_coeffs(24000.0, 48000, 0.707) catch {
    @filter.FilterError::InvalidFrequency(f) => assert_true(f == 24000.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrequency")
  }
  try @filter.highpass_coeffs(1000.0, 48000, 0.0) catch {
    @filter.FilterError::InvalidQ(q) => assert_true(q == 0.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidQ")
  }
}

///|
test "lowpass passes dc and blocks nyquist-ish" {
  let coeffs = try
    @filter.lowpass_coeffs(1000.0, 48000, 0.7071067811865476)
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
    @filter.highpass_coeffs(1000.0, 48000, 0.7071067811865476)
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
    @filter.lowpass_coeffs(500.0, 48000, 0.7071067811865476)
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
    @filter.lowpass_coeffs(1000.0, 48000, 0.7071067811865476)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let filt = @filter.Biquad::new(coeffs)
  let input : Array[Double] = Array::make(4096, 0.5)
  b.bench(fn() { b.keep(filt.process_block(input)) })
}
