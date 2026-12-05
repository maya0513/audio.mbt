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
