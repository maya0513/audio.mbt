///|
test "clamp_unit" {
  assert_true(@sample.clamp_unit(0.5) == 0.5)
  assert_true(@sample.clamp_unit(2.0) == 1.0)
  assert_true(@sample.clamp_unit(-2.0) == -1.0)
  assert_true(@sample.clamp_unit(1.0) == 1.0)
  assert_true(@sample.clamp_unit(-1.0) == -1.0)
  assert_true(@sample.clamp_unit(0.0) == 0.0)
}

///|
test "clamp_int16" {
  @debug.assert_eq(@sample.clamp_int16(0), 0)
  @debug.assert_eq(@sample.clamp_int16(32767), 32767)
  @debug.assert_eq(@sample.clamp_int16(40000), 32767)
  @debug.assert_eq(@sample.clamp_int16(-32768), -32768)
  @debug.assert_eq(@sample.clamp_int16(-40000), -32768)
}

///|
test "clamp_int16 range property" {
  @quickcheck.check(
    fn(v : Int32) {
      let r = @sample.clamp_int16(v)
      r >= -32768 && r <= 32767
    },
    count=100,
    seed=37,
  )
}

///|
test "double_to_int16" {
  @debug.assert_eq(@sample.double_to_int16(0.0), 0)
  @debug.assert_eq(@sample.double_to_int16(1.0), 32767)
  @debug.assert_eq(@sample.double_to_int16(-1.0), -32767)
  @debug.assert_eq(@sample.double_to_int16(2.0), 32767)
  @debug.assert_eq(@sample.double_to_int16(-2.0), -32767)
  @debug.assert_eq(@sample.double_to_int16(0.5), 16384)
  @debug.assert_eq(@sample.double_to_int16(-0.5), -16383)
}

///|
test "int16_to_double" {
  assert_true(@sample.int16_to_double(0) == 0.0)
  assert_true(@sample.int16_to_double(-32768) == -1.0)
  assert_true(@sample.int16_to_double(32767) == 32767.0 / 32768.0)
  assert_true(@sample.int16_to_double(40000) == 32767.0 / 32768.0)
  assert_true(@sample.int16_to_double(-40000) == -1.0)
}

///|
test "int16 roundtrip is close" {
  for v in [0, 1000, -1000, 32767, -32768, 12345] {
    let back = @sample.double_to_int16(@sample.int16_to_double(v))
    assert_true((back - @sample.clamp_int16(v)).abs() <= 1)
  }
}

///|
test "double_to_int32" {
  @debug.assert_eq(@sample.double_to_int32(0.0), 0)
  @debug.assert_eq(@sample.double_to_int32(1.0), 2147483647)
  @debug.assert_eq(@sample.double_to_int32(-1.0), -2147483647 - 1)
  @debug.assert_eq(@sample.double_to_int32(5.0), 2147483647)
  @debug.assert_eq(@sample.double_to_int32(-5.0), -2147483647 - 1)
  @debug.assert_eq(@sample.double_to_int32(0.5), 1073741824)
}

///|
test "int32_to_double" {
  assert_true(@sample.int32_to_double(0) == 0.0)
  assert_true(@sample.int32_to_double(-2147483647 - 1) == -1.0)
  assert_true(@sample.int32_to_double(1073741824) == 0.5)
}

///|
test "float conversion" {
  assert_true(@sample.double_to_float(0.5) == 0.5F)
  assert_true(@sample.double_to_float(3.0) == 1.0F)
  assert_true(@sample.double_to_float(-3.0) == -1.0F)
  assert_true(@sample.float_to_double(0.25F) == 0.25)
}

///|
test "db gain conversion" {
  assert_true(@sample.db_to_gain(0.0).is_close(1.0))
  assert_true(@sample.db_to_gain(20.0).is_close(10.0))
  assert_true(@sample.db_to_gain(-20.0).is_close(0.1))
  assert_true(
    (try @sample.gain_to_db(1.0) catch {
      _ => -999.0
    } noraise {
      v => v
    }).is_close(0.0),
  )
  assert_true(
    (try @sample.gain_to_db(10.0) catch {
      _ => -999.0
    } noraise {
      v => v
    }).is_close(20.0),
  )
}

///|
test "gain_to_db rejects non-positive gain" {
  try @sample.gain_to_db(0.0) catch {
    @sample.SampleError::NonPositiveGain(g) => assert_true(g == 0.0)
  } noraise {
    _ => fail("expected NonPositiveGain")
  }
  try @sample.gain_to_db(-2.0) catch {
    @sample.SampleError::NonPositiveGain(g) => assert_true(g == -2.0)
  } noraise {
    _ => fail("expected NonPositiveGain")
  }
}

///|
test "bench sample double_to_int16 block 4096" (b : @bench.T) {
  let input : Array[Double] = Array::make(4096, 0.5)
  let out : Array[Int32] = Array::make(4096, 0)
  b.bench(fn() {
    for i in 0..<4096 {
      out[i] = @sample.double_to_int16(input[i])
    }
    b.keep(out)
  })
}

///|
test "ditherer is deterministic" {
  let a = @sample.Ditherer::new(42U)
  let b = @sample.Ditherer::new(42U)
  for _ in 0..<100 {
    @debug.assert_eq(a.quantize_int16(0.3), b.quantize_int16(0.3))
  }
  // Seed 0 is the remapped constant, so it matches that seed.
  let z = @sample.Ditherer::new(0U)
  let g = @sample.Ditherer::new(0x9E3779B9U)
  for _ in 0..<16 {
    @debug.assert_eq(z.quantize_int32(0.1), g.quantize_int32(0.1))
  }
  // A different seed gives a different dither sequence.
  let c = @sample.Ditherer::new(43U)
  let d = @sample.Ditherer::new(42U)
  let mut differ = false
  for _ in 0..<100 {
    if c.quantize_int16(0.0) != d.quantize_int16(0.0) {
      differ = true
    }
  }
  assert_true(differ)
}

///|
test "dithered quantisation of zero spans one lsb" {
  let d = @sample.Ditherer::new(7U)
  let seen : Array[Int32] = []
  let mut sum = 0
  for _ in 0..<4000 {
    let v = d.quantize_int16(0.0)
    assert_true(v >= -1 && v <= 1)
    if !seen.contains(v) {
      seen.push(v)
    }
    sum = sum + v
  }
  // TPDF dither reaches all three neighbouring codes and is
  // unbiased: the mean stays within a small fraction of an LSB.
  @debug.assert_eq(seen.length(), 3)
  assert_true((sum.to_double() / 4000.0).abs() < 0.05)
}

///|
test "dithered quantisation tracks the undithered value" {
  let d = @sample.Ditherer::new(99U)
  for _ in 0..<200 {
    let v = d.quantize_int16(0.5)
    assert_true(v == 16383 || v == 16384 || v == 16385)
  }
  let d32 = @sample.Ditherer::new(99U)
  let centre = @sample.double_to_int32(0.25)
  for _ in 0..<50 {
    let v = d32.quantize_int32(0.25)
    assert_true((v - centre).abs() <= 1)
  }
}
