///|
test "window values" {
  let hann = try @window.make_window(@window.WindowKind::Hann, 5) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(hann[0] == 0.0)
  assert_true(hann[2].is_close(1.0))
  assert_true(hann[4].is_close(0.0))
  let rect = try @window.make_window(@window.WindowKind::Rectangular, 3) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(rect, [1.0, 1.0, 1.0])
  let hamming = try @window.make_window(@window.WindowKind::Hamming, 5) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(hamming[0].is_close(0.08))
  assert_true(hamming[2].is_close(1.0))
  let single = try @window.make_window(@window.WindowKind::Hann, 1) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(single, [1.0])
}

///|
test "window errors" {
  try @window.window_value(@window.WindowKind::Hann, length=0, index=0) catch {
    @window.WindowError::InvalidLength(n) => @debug.assert_eq(n, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
  try @window.window_value(@window.WindowKind::Hann, length=4, index=4) catch {
    @window.WindowError::IndexOutOfRange(index~, length~) => {
      @debug.assert_eq(index, 4)
      @debug.assert_eq(length, 4)
    }
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected IndexOutOfRange")
  }
  try @window.window_value(@window.WindowKind::Hann, length=4, index=-1) catch {
    @window.WindowError::IndexOutOfRange(index~, ..) =>
      @debug.assert_eq(index, -1)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected IndexOutOfRange")
  }
  try @window.make_window(@window.WindowKind::Hann, -2) catch {
    @window.WindowError::InvalidLength(n) => @debug.assert_eq(n, -2)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
  try @window.apply_window([], @window.WindowKind::Hann) catch {
    @window.WindowError::InvalidLength(n) => @debug.assert_eq(n, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidLength")
  }
}

///|
test "apply_window" {
  let out = try
    @window.apply_window([1.0, 1.0, 1.0], @window.WindowKind::Hann)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(out[0] == 0.0)
  assert_true(out[1].is_close(1.0))
  assert_true(out[2].is_close(0.0))
}

///|
test "extended window values" {
  let kinds : Array[@window.WindowKind] = [
    @window.WindowKind::Blackman,
    @window.WindowKind::BlackmanHarris,
    @window.WindowKind::FlatTop,
    @window.WindowKind::Bartlett,
    @window.WindowKind::Welch,
    @window.WindowKind::Kaiser(8.6),
  ]
  for kind in kinds {
    let w = try @window.make_window(kind, 9) catch {
      _ => fail("unexpected")
    } noraise {
      v => v
    }
    // Every extended window peaks at 1.0 in the centre.
    assert_true(w[4].is_close(1.0, absolute_tolerance=0.000001))
    // ... and is symmetric.
    for i in 0..<9 {
      assert_true(w[i].is_close(w[8 - i], absolute_tolerance=0.000000001))
    }
  }
  // Blackman and Bartlett reach (nearly) zero at the edges.
  let blackman = try
    @window.make_window(@window.WindowKind::Blackman, 9)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(blackman[0].is_close(0.0, absolute_tolerance=0.000000001))
  let bartlett = try
    @window.make_window(@window.WindowKind::Bartlett, 5)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(bartlett, [0.0, 0.5, 1.0, 0.5, 0.0])
  let welch = try @window.make_window(@window.WindowKind::Welch, 5) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(welch[0] == 0.0)
  assert_true(welch[1].is_close(0.75))
  // Kaiser with beta 0 is rectangular: I0(0) = 1 everywhere.
  let k0 = try @window.make_window(@window.WindowKind::Kaiser(0.0), 7) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  for v in k0 {
    assert_true(v.is_close(1.0, absolute_tolerance=0.000000001))
  }
  // A length-1 window is 1.0 for the new kinds too.
  let single = try
    @window.window_value(@window.WindowKind::Kaiser(5.0), length=1, index=0)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(single == 1.0)
}

///|
test "extended window reference values" {
  // Reference values derived from the published coefficient
  // tables, evaluated independently of the implementation:
  // at length 101, index 0 is the edge (phase 0, t = -1) and
  // index 25 is the quarter point (phase pi/2, t = -0.5, where
  // cos(phase) = 0, cos(2*phase) = -1, cos(4*phase) = 1).
  let value = fn(kind : @window.WindowKind, index : Int32) -> Double raise {
    try @window.window_value(kind, length=101, index~) catch {
      _ => fail("unexpected")
    } noraise {
      v => v
    }
  }
  // Kaiser(8.6): the edge is I0(0)/I0(8.6) = 1/I0(8.6) with
  // I0(8.6) = 750.4611595631661..., and the quarter point is
  // I0(8.6*sqrt(0.75))/I0(8.6). Both pin the Bessel series.
  assert_true(
    value(@window.WindowKind::Kaiser(8.6), 0).is_close(
      0.0013325139979024193,
      absolute_tolerance=0.000000001,
    ),
  )
  assert_true(
    value(@window.WindowKind::Kaiser(8.6), 25).is_close(
      0.3403936224401885,
      absolute_tolerance=0.000000001,
    ),
  )
  // Blackman-Harris: edge = a0 - a1 + a2 - a3 = 0.00006,
  // quarter = a0 - a2 = 0.21747.
  assert_true(
    value(@window.WindowKind::BlackmanHarris, 0).is_close(
      0.00006,
      absolute_tolerance=0.000000001,
    ),
  )
  assert_true(
    value(@window.WindowKind::BlackmanHarris, 25).is_close(
      0.21747,
      absolute_tolerance=0.000000001,
    ),
  )
  // Flat top: edge = a0 - a1 + a2 - a3 + a4 = -0.000421051,
  // quarter = a0 - a2 + a4 = -0.05473684 (the flat-top window
  // dips slightly negative at the quarter point).
  assert_true(
    value(@window.WindowKind::FlatTop, 0).is_close(
      -0.000421051,
      absolute_tolerance=0.000000001,
    ),
  )
  assert_true(
    value(@window.WindowKind::FlatTop, 25).is_close(
      -0.05473684,
      absolute_tolerance=0.000000001,
    ),
  )
  // Blackman quarter = a0 - a2 = 0.34; Bartlett and Welch at
  // t = -0.5 are 1 - |t| = 0.5 and 1 - t^2 = 0.75 exactly.
  assert_true(
    value(@window.WindowKind::Blackman, 25).is_close(
      0.34,
      absolute_tolerance=0.000000001,
    ),
  )
  assert_true(value(@window.WindowKind::Bartlett, 25) == 0.5)
  assert_true(value(@window.WindowKind::Welch, 25) == 0.75)
}
