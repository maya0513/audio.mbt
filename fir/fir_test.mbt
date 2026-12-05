///|
test "convolve known values" {
  @debug.assert_eq(@fir.convolve([1.0, 2.0, 3.0], [1.0, 1.0]), [
    1.0, 3.0, 5.0, 3.0,
  ])
  @debug.assert_eq(@fir.convolve([], [1.0]), [])
  @debug.assert_eq(@fir.convolve([1.0], []), [])
  @debug.assert_eq(@fir.convolve([2.0], [3.0]), [6.0])
}

///|
test "convolve_fft agrees with convolve" {
  let signal : Array[Double] = Array::make(100, 0.0)
  for i in 0..<100 {
    signal[i] = @math.sin(i.to_double() * 0.7) + 0.3 * (i % 5).to_double()
  }
  let kernel : Array[Double] = Array::make(17, 0.0)
  for i in 0..<17 {
    kernel[i] = @math.cos(i.to_double() * 0.3) / 17.0
  }
  let direct = @fir.convolve(signal, kernel)
  let fast = try @fir.convolve_fft(signal, kernel) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(direct.length(), fast.length())
  for i in 0..<direct.length() {
    assert_true((direct[i] - fast[i]).abs() < 0.000000001)
  }
  let empty = try @fir.convolve_fft([], [1.0]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(empty, [])
}

///|
test "lowpass design properties" {
  let h = try
    @fir.design_lowpass(
      taps=101,
      cutoff=1000.0,
      sample_rate=48000,
      kind=@window.WindowKind::Blackman,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  // Unity DC gain and exact symmetry (linear phase).
  let mut sum = 0.0
  for v in h {
    sum = sum + v
  }
  assert_true(sum.is_close(1.0, absolute_tolerance=0.000000001))
  for i in 0..<101 {
    assert_true(h[i].is_close(h[100 - i], absolute_tolerance=0.000000000001))
  }
  // DC passes, a 12 kHz sine (cutoff 1 kHz) is strongly attenuated
  // in the steady region.
  let signal : Array[Double] = Array::make(4000, 0.0)
  for i in 0..<4000 {
    signal[i] = @math.sin(2.0 * @math.PI * 12000.0 * i.to_double() / 48000.0)
  }
  let filtered = @fir.convolve(signal, h)
  let mut amp = 0.0
  for i in 2000..<4000 {
    if filtered[i].abs() > amp {
      amp = filtered[i].abs()
    }
  }
  assert_true(amp < 0.001)
  let dc = @fir.convolve(Array::make(500, 1.0), h)
  assert_true(dc[300].is_close(1.0, absolute_tolerance=0.000001))
}

///|
test "highpass design properties" {
  let h = try
    @fir.design_highpass(
      taps=101,
      cutoff=1000.0,
      sample_rate=48000,
      kind=@window.WindowKind::Hann,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  // Zero DC gain.
  let mut sum = 0.0
  for v in h {
    sum = sum + v
  }
  assert_true(sum.abs() < 0.000000001)
  // A 12 kHz sine passes with near-unity amplitude.
  let signal : Array[Double] = Array::make(4000, 0.0)
  for i in 0..<4000 {
    signal[i] = @math.sin(2.0 * @math.PI * 12000.0 * i.to_double() / 48000.0)
  }
  let filtered = @fir.convolve(signal, h)
  let mut amp = 0.0
  for i in 3000..<4000 {
    if filtered[i].abs() > amp {
      amp = filtered[i].abs()
    }
  }
  assert_true(amp.is_close(1.0, absolute_tolerance=0.01))
}

///|
test "fir design errors" {
  try
    @fir.design_lowpass(
      taps=0,
      cutoff=1000.0,
      sample_rate=48000,
      kind=@window.WindowKind::Hann,
    )
  catch {
    @fir.FirError::InvalidTaps(t) => @debug.assert_eq(t, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidTaps")
  }
  try
    @fir.design_lowpass(
      taps=101,
      cutoff=1000.0,
      sample_rate=0,
      kind=@window.WindowKind::Hann,
    )
  catch {
    @fir.FirError::InvalidSampleRate(r) => @debug.assert_eq(r, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSampleRate")
  }
  try
    @fir.design_lowpass(
      taps=101,
      cutoff=24000.0,
      sample_rate=48000,
      kind=@window.WindowKind::Hann,
    )
  catch {
    @fir.FirError::InvalidCutoff(f) => assert_true(f == 24000.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidCutoff")
  }
  // Even tap counts are rejected for the high-pass.
  try
    @fir.design_highpass(
      taps=100,
      cutoff=1000.0,
      sample_rate=48000,
      kind=@window.WindowKind::Hann,
    )
  catch {
    @fir.FirError::InvalidTaps(t) => @debug.assert_eq(t, 100)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidTaps")
  }
  // The negative side of each boundary (the zero cases are
  // covered above).
  try
    @fir.design_lowpass(
      taps=-5,
      cutoff=1000.0,
      sample_rate=48000,
      kind=@window.WindowKind::Hann,
    )
  catch {
    @fir.FirError::InvalidTaps(t) => @debug.assert_eq(t, -5)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidTaps")
  }
  try
    @fir.design_lowpass(
      taps=101,
      cutoff=1000.0,
      sample_rate=-48000,
      kind=@window.WindowKind::Hann,
    )
  catch {
    @fir.FirError::InvalidSampleRate(r) => @debug.assert_eq(r, -48000)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidSampleRate")
  }
  try
    @fir.design_lowpass(
      taps=101,
      cutoff=-100.0,
      sample_rate=48000,
      kind=@window.WindowKind::Hann,
    )
  catch {
    @fir.FirError::InvalidCutoff(f) => assert_true(f == -100.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidCutoff")
  }
}

///|
test "bench convolve_fft 4096 by 255" (b : @bench.T) {
  let signal : Array[Double] = Array::make(4096, 0.25)
  let kernel = try
    @fir.design_lowpass(
      taps=255,
      cutoff=4000.0,
      sample_rate=48000,
      kind=@window.WindowKind::Blackman,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  b.bench(fn() {
    let out = try @fir.convolve_fft(signal, kernel) catch {
      _ => []
    } noraise {
      v => v
    }
    b.keep(out)
  })
}

///|
test "bench convolve 4096 by 255" (b : @bench.T) {
  let signal : Array[Double] = Array::make(4096, 0.25)
  let kernel = try
    @fir.design_lowpass(
      taps=255,
      cutoff=4000.0,
      sample_rate=48000,
      kind=@window.WindowKind::Blackman,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  b.bench(fn() { b.keep(@fir.convolve(signal, kernel)) })
}
