///|
test "complex arithmetic" {
  let a = @fft.Complex::new(1.0, 2.0)
  let b = @fft.Complex::new(3.0, -1.0)
  @debug.assert_eq(a.add(b), @fft.Complex::new(4.0, 1.0))
  @debug.assert_eq(a.sub(b), @fft.Complex::new(-2.0, 3.0))
  @debug.assert_eq(a.mul(b), @fft.Complex::new(5.0, 5.0))
  @debug.assert_eq(a.conj(), @fft.Complex::new(1.0, -2.0))
  assert_true(@fft.Complex::new(3.0, 4.0).magnitude() == 5.0)
  @debug.assert_eq(@fft.Complex::zero(), @fft.Complex::new(0.0, 0.0))
}

///|
test "is_power_of_two" {
  assert_true(@fft.is_power_of_two(1))
  assert_true(@fft.is_power_of_two(2))
  assert_true(@fft.is_power_of_two(1024))
  assert_true(!@fft.is_power_of_two(0))
  assert_true(!@fft.is_power_of_two(3))
  assert_true(!@fft.is_power_of_two(-2))
}

///|
test "fft of impulse and constant" {
  let impulse = try
    @fft.fft([
      @fft.Complex::new(1.0, 0.0),
      @fft.Complex::zero(),
      @fft.Complex::zero(),
      @fft.Complex::zero(),
    ])
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  for bin in impulse {
    assert_true(bin.re.is_close(1.0) && bin.im.is_close(0.0))
  }
  let constant = try
    @fft.fft(Array::make(4, @fft.Complex::new(1.0, 0.0)))
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(constant[0].re.is_close(4.0))
  for k in 1..<4 {
    assert_true(
      constant[k].magnitude().is_close(0.0, absolute_tolerance=0.000000001),
    )
  }
  let single = try @fft.fft([@fft.Complex::new(2.0, 1.0)]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(single, [@fft.Complex::new(2.0, 1.0)])
}

///|
test "fft rejects non power of two" {
  try @fft.fft(Array::make(3, @fft.Complex::zero())) catch {
    @fft.FftError::InvalidLength(n) => @debug.assert_eq(n, 3)
  } noraise {
    _ => fail("expected InvalidLength")
  }
  try @fft.fft([]) catch {
    @fft.FftError::InvalidLength(n) => @debug.assert_eq(n, 0)
  } noraise {
    _ => fail("expected InvalidLength")
  }
  try @fft.ifft(Array::make(6, @fft.Complex::zero())) catch {
    @fft.FftError::InvalidLength(n) => @debug.assert_eq(n, 6)
  } noraise {
    _ => fail("expected InvalidLength")
  }
  try @fft.magnitude_spectrum([1.0, 2.0, 3.0]) catch {
    @fft.FftError::InvalidLength(n) => @debug.assert_eq(n, 3)
  } noraise {
    _ => fail("expected InvalidLength")
  }
}

///|
test "ifft roundtrip" {
  let input = [
    @fft.Complex::new(0.5, 0.0),
    @fft.Complex::new(-1.25, 0.5),
    @fft.Complex::new(3.0, -2.0),
    @fft.Complex::new(0.0, 1.0),
    @fft.Complex::new(2.0, 2.0),
    @fft.Complex::new(-0.5, 0.25),
    @fft.Complex::new(1.0, 0.0),
    @fft.Complex::new(0.75, -0.75),
  ]
  let roundtrip = try
    @fft.ifft(
      try @fft.fft(input) catch {
        _ => fail("unexpected")
      } noraise {
        v => v
      },
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  for i in 0..<input.length() {
    assert_true(
      roundtrip[i].re.is_close(input[i].re, absolute_tolerance=0.000000001),
    )
    assert_true(
      roundtrip[i].im.is_close(input[i].im, absolute_tolerance=0.000000001),
    )
  }
}

///|
test "magnitude spectrum finds the tone bin" {
  // 8 samples of a sine completing exactly 2 cycles: energy in bin 2.
  let samples : Array[Double] = []
  for i in 0..<8 {
    samples.push(@math.sin(2.0 * @math.PI * 2.0 * i.to_double() / 8.0))
  }
  let spectrum = try @fft.magnitude_spectrum(samples) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(spectrum.length(), 5)
  assert_true(spectrum[2].is_close(4.0, absolute_tolerance=0.000000001))
  assert_true(spectrum[0].is_close(0.0, absolute_tolerance=0.000000001))
  assert_true(spectrum[1].is_close(0.0, absolute_tolerance=0.000000001))
}

///|
test "bench fft 1024" (b : @bench.T) {
  let input : Array[@fft.Complex] = Array::make(
    1024,
    @fft.Complex::new(0.5, -0.25),
  )
  b.bench(fn() {
    let out = try @fft.fft(input) catch {
      _ => []
    } noraise {
      v => v
    }
    b.keep(out)
  })
}

///|
test "bench ifft 1024" (b : @bench.T) {
  let input : Array[@fft.Complex] = Array::make(
    1024,
    @fft.Complex::new(0.5, -0.25),
  )
  b.bench(fn() {
    let out = try @fft.ifft(input) catch {
      _ => []
    } noraise {
      v => v
    }
    b.keep(out)
  })
}

///|
test "bench magnitude spectrum 1024" (b : @bench.T) {
  let input : Array[Double] = Array::make(1024, 0.5)
  b.bench(fn() {
    let out = try @fft.magnitude_spectrum(input) catch {
      _ => []
    } noraise {
      v => v
    }
    b.keep(out)
  })
}

///|
test "fft of a shifted impulse has the exact phase rotation" {
  // DFT of [0, 1, 0, 0] is [1, -i, -1, i] for the forward
  // (negative-angle) convention.
  let input = [
    @fft.Complex::zero(),
    @fft.Complex::new(1.0, 0.0),
    @fft.Complex::zero(),
    @fft.Complex::zero(),
  ]
  let out = try @fft.fft(input) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(out[0].re.is_close(1.0, absolute_tolerance=0.000000001))
  assert_true(out[1].re.is_close(0.0, absolute_tolerance=0.000000001))
  assert_true(out[1].im.is_close(-1.0, absolute_tolerance=0.000000001))
  assert_true(out[2].re.is_close(-1.0, absolute_tolerance=0.000000001))
  assert_true(out[3].im.is_close(1.0, absolute_tolerance=0.000000001))
}
