///|
test "resample identity rate reproduces the input" {
  let n = 512
  let samples : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    samples[i] = @math.sin(2.0 * @math.PI * 440.0 * i.to_double() / 44100.0)
  }
  let out = try
    @resample.resample(samples, from_rate=44100, to_rate=44100)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(out.length(), n)
  for i in 0..<n {
    assert_true((out[i] - samples[i]).abs() < 0.001)
  }
}

///|
test "resample constant signal is exactly constant" {
  let samples : Array[Double] = Array::make(300, 0.7)
  let up = try
    @resample.resample(samples, from_rate=44100, to_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(up.length(), 327)
  for v in up {
    assert_true(v.is_close(0.7, absolute_tolerance=0.000000001))
  }
  let down = try
    @resample.resample(samples, from_rate=48000, to_rate=24000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(down.length(), 150)
  for v in down {
    assert_true(v.is_close(0.7, absolute_tolerance=0.000000001))
  }
}

///|
test "resample upsampled sine interpolates the original" {
  let n = 480
  let samples : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    samples[i] = @math.sin(2.0 * @math.PI * 1000.0 * i.to_double() / 48000.0)
  }
  let out = try
    @resample.resample(samples, from_rate=48000, to_rate=96000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(out.length(), 960)
  // Even output samples sit on the original samples.
  for i in 0..<n {
    assert_true((out[2 * i] - samples[i]).abs() < 0.001)
  }
  // Odd output samples sit near the true sine in the interior
  // (near the edges the kernel is truncated and less exact).
  for i in 32..<(n - 32) {
    let expected = @math.sin(
      2.0 * @math.PI * 1000.0 * (2 * i + 1).to_double() / 96000.0,
    )
    assert_true((out[2 * i + 1] - expected).abs() < 0.001)
  }
}

///|
test "resample downsampled sine tracks the original" {
  let n = 960
  let samples : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    samples[i] = @math.sin(2.0 * @math.PI * 1000.0 * i.to_double() / 96000.0)
  }
  let out = try
    @resample.resample(samples, from_rate=96000, to_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(out.length(), 480)
  for i in 40..<440 {
    assert_true((out[i] - samples[2 * i]).abs() < 0.001)
  }
}

///|
test "resample errors and empty input" {
  try @resample.resample([1.0], from_rate=0, to_rate=48000) catch {
    @resample.ResampleError::InvalidRate(r) => @debug.assert_eq(r, 0)
  } noraise {
    _ => fail("expected InvalidRate")
  }
  try @resample.resample([1.0], from_rate=44100, to_rate=-1) catch {
    @resample.ResampleError::InvalidRate(r) => @debug.assert_eq(r, -1)
  } noraise {
    _ => fail("expected InvalidRate")
  }
  let empty = try @resample.resample([], from_rate=44100, to_rate=48000) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(empty, [])
}

///|
test "bench resample 4096 from 44100 to 48000" (b : @bench.T) {
  let samples : Array[Double] = Array::make(4096, 0.0)
  for i in 0..<4096 {
    samples[i] = @math.sin(2.0 * @math.PI * 440.0 * i.to_double() / 44100.0)
  }
  b.bench(fn() {
    let out = try
      @resample.resample(samples, from_rate=44100, to_rate=48000)
    catch {
      _ => []
    } noraise {
      v => v
    }
    b.keep(out)
  })
}

///|
test "resample many-phase rate pair uses the direct loop" {
  // gcd(44100, 47999) = 1, so the phase count exceeds the
  // table limit and the direct per-tap loop runs. A constant
  // signal still comes out constant (weight normalisation).
  let samples : Array[Double] = Array::make(300, 0.7)
  let out = try
    @resample.resample(samples, from_rate=44100, to_rate=47999)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(out.length(), 327)
  for v in out {
    assert_true(v.is_close(0.7, absolute_tolerance=0.000000001))
  }
}

///|
test "resample downsampling attenuates above the output Nyquist" {
  // A 30 kHz sine sampled at 96 kHz sits above the 24 kHz
  // Nyquist of the 48 kHz output. With the anti-aliasing
  // kernel stretch it must be filtered out (measured
  // steady-state peak is about 0.0002); without the stretch
  // it would alias to 18 kHz at nearly full amplitude.
  let n = 9600
  let samples : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    samples[i] = @math.sin(2.0 * @math.PI * 30000.0 * i.to_double() / 96000.0)
  }
  let out = try
    @resample.resample(samples, from_rate=96000, to_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let mut peak = 0.0
  for i in 200..<4600 {
    if out[i].abs() > peak {
      peak = out[i].abs()
    }
  }
  assert_true(peak < 0.05)
}
