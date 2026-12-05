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
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
  try @fft.fft([]) catch {
    @fft.FftError::InvalidLength(n) => @debug.assert_eq(n, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
  try @fft.ifft(Array::make(6, @fft.Complex::zero())) catch {
    @fft.FftError::InvalidLength(n) => @debug.assert_eq(n, 6)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
  try @fft.magnitude_spectrum([1.0, 2.0, 3.0]) catch {
    @fft.FftError::InvalidLength(n) => @debug.assert_eq(n, 3)
    _ => fail("wrong error")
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

///|
fn assert_complex_close(
  a : Array[@fft.Complex],
  b : Array[@fft.Complex],
  tol : Double,
) -> Unit raise {
  @debug.assert_eq(a.length(), b.length())
  for i in 0..<a.length() {
    assert_true((a[i].re - b[i].re).abs() < tol)
    assert_true((a[i].im - b[i].im).abs() < tol)
  }
}

///|
test "fft_real matches fft of the complex embedding" {
  let n = 64
  let samples : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    samples[i] = @math.sin(2.0 * @math.PI * 3.0 * i.to_double() / n.to_double()) +
      0.5 *
      @math.cos(2.0 * @math.PI * 11.0 * i.to_double() / n.to_double() + 0.3)
  }
  let via_real = try @fft.fft_real(samples) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let embedded : Array[@fft.Complex] = Array::make(n, @fft.Complex::zero())
  for i in 0..<n {
    embedded[i] = @fft.Complex::new(samples[i], 0.0)
  }
  let via_fft = try @fft.fft(embedded) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_complex_close(via_real, via_fft, 0.000000001)
  // Single sample and error cases.
  let one = try @fft.fft_real([2.5]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(one, [@fft.Complex::new(2.5, 0.0)])
  try @fft.fft_real([1.0, 2.0, 3.0]) catch {
    @fft.FftError::InvalidLength(m) => @debug.assert_eq(m, 3)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
}

///|
test "dft matches a naive dft and fft" {
  // Odd length 7, naive O(n^2) reference computed here.
  let n = 7
  let input : Array[@fft.Complex] = Array::make(n, @fft.Complex::zero())
  for i in 0..<n {
    input[i] = @fft.Complex::new(
      (i - 3).to_double() * 0.25,
      (i % 3).to_double() - 1.0,
    )
  }
  let got = try @fft.dft(input) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let expected : Array[@fft.Complex] = Array::make(n, @fft.Complex::zero())
  for k in 0..<n {
    let mut re = 0.0
    let mut im = 0.0
    for j in 0..<n {
      let angle = -2.0 * @math.PI * (j * k).to_double() / n.to_double()
      let c = @fft.Complex::new(@math.cos(angle), @math.sin(angle))
      let t = input[j].mul(c)
      re = re + t.re
      im = im + t.im
    }
    expected[k] = @fft.Complex::new(re, im)
  }
  assert_complex_close(got, expected, 0.000000001)
  // Length 100 (not a power of two): spot-check bins against the naive sum.
  let n2 = 100
  let input2 : Array[@fft.Complex] = Array::make(n2, @fft.Complex::zero())
  for i in 0..<n2 {
    input2[i] = @fft.Complex::new(
      @math.sin(2.0 * @math.PI * 5.0 * i.to_double() / n2.to_double()),
      0.0,
    )
  }
  let got2 = try @fft.dft(input2) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(got2[5].magnitude().is_close(50.0, absolute_tolerance=0.0001))
  assert_true(got2[95].magnitude().is_close(50.0, absolute_tolerance=0.0001))
  assert_true(got2[0].magnitude() < 0.0001)
  // Power-of-two lengths agree with fft, length 1 is the identity.
  let p2 : Array[@fft.Complex] = Array::make(16, @fft.Complex::zero())
  for i in 0..<16 {
    p2[i] = @fft.Complex::new(i.to_double(), -i.to_double())
  }
  let via_dft = try @fft.dft(p2) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let via_fft = try @fft.fft(p2) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_complex_close(via_dft, via_fft, 0.000000001)
  let one = try @fft.dft([@fft.Complex::new(3.0, -2.0)]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(one, [@fft.Complex::new(3.0, -2.0)])
  try @fft.dft([]) catch {
    @fft.FftError::InvalidLength(m) => @debug.assert_eq(m, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
}

///|
test "dct2 and dct3" {
  // A constant signal concentrates in bin 0 with value 2N.
  let x = [1.0, 1.0, 1.0, 1.0]
  let y = try @fft.dct2(x) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(y[0].is_close(8.0, absolute_tolerance=0.000000001))
  for k in 1..<4 {
    assert_true(y[k].abs() < 0.000000001)
  }
  // Round trip: dct3(dct2(x)) = 2N x.
  let v = [0.25, -1.5, 2.0, 0.75, -0.5, 1.25, 0.0, 3.0]
  let a = try @fft.dct2(v) catch {
    _ => fail("unexpected")
  } noraise {
    r => r
  }
  let b = try @fft.dct3(a) catch {
    _ => fail("unexpected")
  } noraise {
    r => r
  }
  for i in 0..<8 {
    assert_true(b[i].is_close(16.0 * v[i], absolute_tolerance=0.000000001))
  }
  try @fft.dct2([]) catch {
    @fft.FftError::InvalidLength(m) => @debug.assert_eq(m, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
  try @fft.dct3([]) catch {
    @fft.FftError::InvalidLength(m) => @debug.assert_eq(m, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
}

///|
test "goertzel matches the fft bin" {
  let n = 128
  let samples : Array[Double] = Array::make(n, 0.0)
  for i in 0..<n {
    samples[i] = @math.sin(
      2.0 * @math.PI * 9.0 * i.to_double() / n.to_double() + 0.5,
    )
  }
  let g = try @fft.goertzel(samples, bin=9) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let embedded : Array[@fft.Complex] = Array::make(n, @fft.Complex::zero())
  for i in 0..<n {
    embedded[i] = @fft.Complex::new(samples[i], 0.0)
  }
  let f = try @fft.fft(embedded) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true((g.re - f[9].re).abs() < 0.000001)
  assert_true((g.im - f[9].im).abs() < 0.000001)
  assert_true(g.magnitude().is_close(64.0, absolute_tolerance=0.001))
  let g0 = try @fft.goertzel(samples, bin=0) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true((g0.re - f[0].re).abs() < 0.000001)
  try @fft.goertzel(samples, bin=128) catch {
    @fft.FftError::InvalidBin(b) => @debug.assert_eq(b, 128)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidBin")
  }
  try @fft.goertzel(samples, bin=-1) catch {
    @fft.FftError::InvalidBin(b) => @debug.assert_eq(b, -1)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidBin")
  }
  try @fft.goertzel([], bin=0) catch {
    @fft.FftError::InvalidLength(m) => @debug.assert_eq(m, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
}

///|
test "bench fft_real 1024" (b : @bench.T) {
  let input : Array[Double] = Array::make(1024, 0.5)
  b.bench(fn() {
    let out = try @fft.fft_real(input) catch {
      _ => []
    } noraise {
      v => v
    }
    b.keep(out)
  })
}

///|
test "bench dft 999" (b : @bench.T) {
  let input : Array[@fft.Complex] = Array::make(
    999,
    @fft.Complex::new(0.5, -0.25),
  )
  b.bench(fn() {
    let out = try @fft.dft(input) catch {
      _ => []
    } noraise {
      v => v
    }
    b.keep(out)
  })
}
