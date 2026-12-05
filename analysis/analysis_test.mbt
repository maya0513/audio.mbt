///|
test "autocorrelation reference values" {
  @debug.assert_eq(@analysis.autocorrelation([1.0, 2.0, 3.0], max_lag=2), [
    14.0, 8.0, 3.0,
  ])
  // max_lag clamps to n - 1.
  @debug.assert_eq(
    @analysis.autocorrelation([1.0, 2.0, 3.0], max_lag=99).length(),
    3,
  )
  @debug.assert_eq(@analysis.autocorrelation([], max_lag=4), [])
  @debug.assert_eq(@analysis.autocorrelation([1.0], max_lag=-1), [])
  // A periodic signal correlates with itself at the period:
  // r[4] for a period-4 signal equals the energy of the
  // overlapping part.
  let x = [1.0, 0.0, -1.0, 0.0, 1.0, 0.0, -1.0, 0.0]
  let r = @analysis.autocorrelation(x, max_lag=4)
  @debug.assert_eq(r[0], 4.0)
  @debug.assert_eq(r[4], 2.0)
  @debug.assert_eq(r[2], -3.0)
}

///|
test "zero crossing rate" {
  assert_true(
    @analysis.zero_crossing_rate([0.0, 1.0, 0.0, -1.0, 0.0, 1.0]) == 0.4,
  )
  assert_true(@analysis.zero_crossing_rate([1.0, 2.0, 3.0]) == 0.0)
  assert_true(@analysis.zero_crossing_rate([1.0, -1.0]) == 1.0)
  assert_true(@analysis.zero_crossing_rate([]) == 0.0)
  assert_true(@analysis.zero_crossing_rate([1.0]) == 0.0)
}

///|
test "spectral centroid" {
  assert_true(@analysis.spectral_centroid([0.0, 0.0, 1.0, 0.0]) == 2.0)
  assert_true(@analysis.spectral_centroid([1.0, 1.0]) == 0.5)
  assert_true(@analysis.spectral_centroid([]) == 0.0)
  assert_true(@analysis.spectral_centroid([0.0, 0.0]) == 0.0)
}

///|
test "spectral flatness" {
  assert_true(
    @analysis.spectral_flatness([1.0, 1.0, 1.0]).is_close(
      1.0,
      absolute_tolerance=1.0e-12,
    ),
  )
  assert_true(@analysis.spectral_flatness([1.0, 0.0]) == 0.0)
  assert_true(@analysis.spectral_flatness([]) == 0.0)
  // A single peak among equals: the geometric mean is
  // 8^(1/4) and the arithmetic mean is 11/4, so the flatness
  // is exactly 8^(1/4) / 2.75 = 0.6115610292754288...
  let f = @analysis.spectral_flatness([1.0, 1.0, 1.0, 8.0])
  assert_true(f.is_close(0.6115610292754288, absolute_tolerance=1.0e-12))
}
