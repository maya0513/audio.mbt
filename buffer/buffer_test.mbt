///|
fn buf(samples : Array[Double]) -> @buffer.AudioBuffer raise {
  try @buffer.AudioBuffer::new(samples, channels=2, sample_rate=48000) catch {
    _ => fail("unexpected buffer error")
  } noraise {
    v => v
  }
}

///|
test "new and accessors" {
  let b = buf([0.0, 0.5, -0.5, 1.0])
  @debug.assert_eq(b.channels, 2)
  @debug.assert_eq(b.sample_rate, 48000)
  @debug.assert_eq(b.frames(), 2)
  assert_true(b.duration_seconds() == 2.0 / 48000.0)
  @debug.assert_eq(b.samples.length(), 4)
}

///|
test "new validation" {
  try @buffer.AudioBuffer::new([0.0], channels=0, sample_rate=48000) catch {
    @buffer.BufferError::InvalidChannels(c) => @debug.assert_eq(c, 0)
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected InvalidChannels")
  }
  try @buffer.AudioBuffer::new([0.0], channels=1, sample_rate=0) catch {
    @buffer.BufferError::InvalidSampleRate(r) => @debug.assert_eq(r, 0)
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected InvalidSampleRate")
  }
  try
    @buffer.AudioBuffer::new([0.0, 0.0, 0.0], channels=2, sample_rate=48000)
  catch {
    @buffer.BufferError::LengthNotMultiple(length~, channels~) => {
      @debug.assert_eq(length, 3)
      @debug.assert_eq(channels, 2)
    }
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected LengthNotMultiple")
  }
}

///|
test "silence" {
  let b = try
    @buffer.AudioBuffer::silence(channels=2, frames=3, sample_rate=44100)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(b.frames(), 3)
  assert_true(b.peak() == 0.0)
  assert_true(b.rms() == 0.0)
  try
    @buffer.AudioBuffer::silence(channels=2, frames=-1, sample_rate=44100)
  catch {
    @buffer.BufferError::InvalidFrames(frames) => @debug.assert_eq(frames, -1)
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected InvalidFrames")
  }
  try
    @buffer.AudioBuffer::silence(channels=0, frames=3, sample_rate=44100)
  catch {
    @buffer.BufferError::InvalidChannels(c) => @debug.assert_eq(c, 0)
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected InvalidChannels")
  }
}

///|
test "channel extraction" {
  let b = buf([0.0, 0.5, -0.5, 1.0])
  let left = try b.channel(0) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let right = try b.channel(1) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(left, [0.0, -0.5])
  @debug.assert_eq(right, [0.5, 1.0])
  try b.channel(2) catch {
    @buffer.BufferError::ChannelOutOfRange(index~, channels~) => {
      @debug.assert_eq(index, 2)
      @debug.assert_eq(channels, 2)
    }
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected ChannelOutOfRange")
  }
  try b.channel(-1) catch {
    @buffer.BufferError::ChannelOutOfRange(index~, ..) =>
      @debug.assert_eq(index, -1)
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected ChannelOutOfRange")
  }
}

///|
test "from_planar roundtrip" {
  let b = try
    @buffer.from_planar([[0.0, -0.5], [0.5, 1.0]], sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(b.samples, [0.0, 0.5, -0.5, 1.0])
  try @buffer.from_planar([], sample_rate=48000) catch {
    @buffer.BufferError::InvalidChannels(c) => @debug.assert_eq(c, 0)
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected InvalidChannels")
  }
  try @buffer.from_planar([[0.0, 1.0], [0.5]], sample_rate=48000) catch {
    @buffer.BufferError::FrameMismatch(expected~, actual~) => {
      @debug.assert_eq(expected, 2)
      @debug.assert_eq(actual, 1)
    }
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected FrameMismatch")
  }
}

///|
test "gain clip peak rms" {
  let b = buf([0.5, -2.0, 0.25, 0.0])
  @debug.assert_eq(b.apply_gain(2.0).samples, [1.0, -4.0, 0.5, 0.0])
  @debug.assert_eq(b.clipped().samples, [0.5, -1.0, 0.25, 0.0])
  assert_true(b.peak() == 2.0)
  let mono = try
    @buffer.AudioBuffer::new(
      [1.0, -1.0, 1.0, -1.0],
      channels=1,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(mono.rms() == 1.0)
  let empty = try
    @buffer.AudioBuffer::new([], channels=1, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(empty.peak() == 0.0)
  assert_true(empty.rms() == 0.0)
}

///|
test "mix" {
  let a = buf([0.25, 0.5, -0.5, 0.0])
  let b = buf([0.25, -0.5, 0.5, 1.0])
  let m = try a.mix(b) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(m.samples, [0.5, 0.0, 0.0, 1.0])
  let mono = try
    @buffer.AudioBuffer::new([0.0, 0.0], channels=1, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  try a.mix(mono) catch {
    @buffer.BufferError::ChannelMismatch(expected~, actual~) => {
      @debug.assert_eq(expected, 2)
      @debug.assert_eq(actual, 1)
    }
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected ChannelMismatch")
  }
  let short = try
    @buffer.AudioBuffer::new([0.0, 0.0], channels=2, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  try a.mix(short) catch {
    @buffer.BufferError::FrameMismatch(expected~, actual~) => {
      @debug.assert_eq(expected, 2)
      @debug.assert_eq(actual, 1)
    }
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected FrameMismatch")
  }
  let other_rate = try
    @buffer.AudioBuffer::new(
      [0.0, 0.0, 0.0, 0.0],
      channels=2,
      sample_rate=44100,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  try a.mix(other_rate) catch {
    @buffer.BufferError::SampleRateMismatch(expected~, actual~) => {
      @debug.assert_eq(expected, 48000)
      @debug.assert_eq(actual, 44100)
    }
    _ => fail("unexpected error kind")
  } noraise {
    _ => fail("expected SampleRateMismatch")
  }
}

///|
test "silence with zero frames is a valid empty buffer" {
  let b = try
    @buffer.AudioBuffer::silence(channels=2, frames=0, sample_rate=44100)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(b.frames(), 0)
  @debug.assert_eq(b.samples.length(), 0)
  assert_true(b.peak() == 0.0)
  assert_true(b.rms() == 0.0)
}

///|
test "bench buffer apply_gain 4096" (b : @bench.T) {
  let a = buf(Array::make(4096, 0.25))
  b.bench(fn() { b.keep(a.apply_gain(0.5)) })
}

///|
test "bench buffer mix 4096" (b : @bench.T) {
  let a = buf(Array::make(4096, 0.25))
  let c = buf(Array::make(4096, 0.125))
  b.bench(fn() {
    b.keep(
      try a.mix(c) catch {
        _ => a
      } noraise {
        v => v
      },
    )
  })
}

///|
test "bench buffer from_planar 2x2048" (b : @bench.T) {
  let a = buf(Array::make(4096, 0.25))
  let planar = [Array::make(2048, 0.25), Array::make(2048, -0.25)]
  b.bench(fn() {
    b.keep(
      try @buffer.from_planar(planar, sample_rate=48000) catch {
        _ => a
      } noraise {
        v => v
      },
    )
  })
}

///|
fn mono(samples : Array[Double]) -> @buffer.AudioBuffer raise {
  @buffer.AudioBuffer::new(samples, channels=1, sample_rate=48000)
}

///|
test "normalize scales to the target peak" {
  let buf = try mono([0.25, -0.5, 0.125]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let out = try buf.normalize(target_peak=1.0) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(out.samples, [0.5, -1.0, 0.25])
  // The original is unchanged.
  @debug.assert_eq(buf.samples, [0.25, -0.5, 0.125])
  // Silent buffers come back unchanged.
  let quiet = try mono([0.0, 0.0]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let qout = try quiet.normalize(target_peak=0.9) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(qout.samples, [0.0, 0.0])
  // Target zero silences the buffer.
  let zout = try buf.normalize(target_peak=0.0) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(zout.samples, [0.0, 0.0, 0.0])
  try buf.normalize(target_peak=-0.5) catch {
    @buffer.BufferError::InvalidPeakTarget(v) => assert_true(v == -0.5)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidPeakTarget")
  }
}

///|
test "fades shape the gain" {
  let buf = try mono([1.0, 1.0, 1.0, 1.0]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let lin = try buf.fade_in(frames=4, curve=@buffer.FadeCurve::Linear) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(lin.samples, [0.0, 0.25, 0.5, 0.75])
  let lout = try buf.fade_out(frames=4, curve=@buffer.FadeCurve::Linear) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(lout.samples, [0.75, 0.5, 0.25, 0.0])
  // Equal power endpoints and monotonicity.
  let ep = try
    buf.fade_in(frames=4, curve=@buffer.FadeCurve::EqualPower)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(ep.samples[0] == 0.0)
  assert_true(ep.samples[1] < ep.samples[2] && ep.samples[2] < ep.samples[3])
  assert_true(ep.samples[3] < 1.0)
  // Interior values are sin((i/frames) * pi/2) exactly:
  // sin(pi/8), sin(pi/4), sin(3pi/8) at frames 1..3 of 4.
  assert_true(
    ep.samples[1].is_close(0.3826834323650898, absolute_tolerance=1.0e-12),
  )
  assert_true(
    ep.samples[2].is_close(0.7071067811865476, absolute_tolerance=1.0e-12),
  )
  assert_true(
    ep.samples[3].is_close(0.9238795325112867, absolute_tolerance=1.0e-12),
  )
  let epo = try
    buf.fade_out(frames=4, curve=@buffer.FadeCurve::EqualPower)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(epo.samples[3] == 0.0)
  assert_true(epo.samples[0] < 1.0 && epo.samples[0] > 0.9)
  // The fade-out mirrors the fade-in: sin(3pi/8), sin(pi/4),
  // sin(pi/8) at frames 0..2 of 4.
  assert_true(
    epo.samples[0].is_close(0.9238795325112867, absolute_tolerance=1.0e-12),
  )
  assert_true(
    epo.samples[1].is_close(0.7071067811865476, absolute_tolerance=1.0e-12),
  )
  assert_true(
    epo.samples[2].is_close(0.3826834323650898, absolute_tolerance=1.0e-12),
  )
  // Zero frames leaves the buffer unchanged; a fade longer
  // than the buffer clamps to the buffer length.
  let same = try buf.fade_in(frames=0, curve=@buffer.FadeCurve::Linear) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(same.samples, [1.0, 1.0, 1.0, 1.0])
  let clamped = try
    buf.fade_in(frames=100, curve=@buffer.FadeCurve::Linear)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(clamped.samples, [0.0, 0.25, 0.5, 0.75])
  // A fade shorter than the buffer leaves the head untouched.
  let partial = try
    buf.fade_out(frames=2, curve=@buffer.FadeCurve::Linear)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(partial.samples, [1.0, 1.0, 0.5, 0.0])
  try buf.fade_in(frames=-1, curve=@buffer.FadeCurve::Linear) catch {
    @buffer.BufferError::InvalidFrames(n) => @debug.assert_eq(n, -1)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrames")
  }
  try buf.fade_out(frames=-1, curve=@buffer.FadeCurve::Linear) catch {
    @buffer.BufferError::InvalidFrames(_) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrames")
  }
}

///|
test "silence detection and trim" {
  let buf = try mono([0.0, 0.001, 0.5, -0.25, 0.0, 0.002, 0.0]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let lead = try buf.leading_silence_frames(threshold=0.01) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(lead, 2)
  let trail = try buf.trailing_silence_frames(threshold=0.01) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(trail, 3)
  let trimmed = try buf.trim_silence(threshold=0.01) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(trimmed.samples, [0.5, -0.25])
  // All-silent trims to empty, keeping the format.
  let quiet = try
    @buffer.AudioBuffer::new(
      [0.0, 0.0, 0.0, 0.0],
      channels=2,
      sample_rate=44100,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let qt = try quiet.trim_silence(threshold=0.1) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(qt.frames(), 0)
  @debug.assert_eq(qt.channels, 2)
  try buf.leading_silence_frames(threshold=-1.0) catch {
    @buffer.BufferError::InvalidThreshold(v) => assert_true(v == -1.0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidThreshold")
  }
  try buf.trailing_silence_frames(threshold=-1.0) catch {
    @buffer.BufferError::InvalidThreshold(_) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidThreshold")
  }
  try buf.trim_silence(threshold=-1.0) catch {
    @buffer.BufferError::InvalidThreshold(_) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidThreshold")
  }
}

///|
test "crossfade mixes the overlap" {
  let a = try mono([1.0, 1.0, 1.0, 1.0]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let b = try mono([0.0, 0.0, 0.0, 0.0]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let out = try
    a.crossfade(b, frames=2, curve=@buffer.FadeCurve::Linear)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(out.frames(), 6)
  @debug.assert_eq(out.samples, [1.0, 1.0, 1.0, 0.5, 0.0, 0.0])
  // Zero overlap is plain concatenation.
  let cat = try
    a.crossfade(b, frames=0, curve=@buffer.FadeCurve::Linear)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(cat.frames(), 8)
  // Equal power: the overlap gains are cos/sin pairs, so two
  // identical signals sum to cos + sin across the overlap.
  let ep = try
    a.crossfade(a, frames=2, curve=@buffer.FadeCurve::EqualPower)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(ep.samples[2], 1.0)
  assert_true(
    ep.samples[3].is_close(1.4142135623730951, absolute_tolerance=1.0e-12),
  )
  // Asymmetric lengths: the overlap limit is the shorter side.
  let short = try mono([2.0, 2.0]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let asym = try
    short.crossfade(a, frames=1, curve=@buffer.FadeCurve::Linear)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(asym.frames(), 5)
  @debug.assert_eq(asym.samples, [2.0, 2.0, 1.0, 1.0, 1.0])
  // Errors: overlap too long, format mismatch, negative.
  try a.crossfade(b, frames=5, curve=@buffer.FadeCurve::Linear) catch {
    @buffer.BufferError::FrameMismatch(expected~, actual~) => {
      @debug.assert_eq(expected, 4)
      @debug.assert_eq(actual, 5)
    }
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected FrameMismatch")
  }
  try a.crossfade(b, frames=-1, curve=@buffer.FadeCurve::Linear) catch {
    @buffer.BufferError::InvalidFrames(_) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidFrames")
  }
  let stereo = try
    @buffer.AudioBuffer::new([0.0, 0.0], channels=2, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  try a.crossfade(stereo, frames=0, curve=@buffer.FadeCurve::Linear) catch {
    @buffer.BufferError::ChannelMismatch(..) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected ChannelMismatch")
  }
  let other_rate = try
    @buffer.AudioBuffer::new([0.0], channels=1, sample_rate=44100)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  try a.crossfade(other_rate, frames=0, curve=@buffer.FadeCurve::Linear) catch {
    @buffer.BufferError::SampleRateMismatch(..) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected SampleRateMismatch")
  }
}

///|
test "mid side roundtrip" {
  let stereo = try
    @buffer.AudioBuffer::new(
      [1.0, 0.5, -0.25, 0.75],
      channels=2,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let (mid, side) = try stereo.mid_side() catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(mid.samples, [0.75, 0.25])
  @debug.assert_eq(side.samples, [0.25, -0.5])
  let back = try @buffer.from_mid_side(mid, side) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(back.samples, stereo.samples)
  // Mono input is rejected, as are mismatched mid/side pairs.
  try mid.mid_side() catch {
    @buffer.BufferError::ChannelMismatch(expected~, actual~) => {
      @debug.assert_eq(expected, 2)
      @debug.assert_eq(actual, 1)
    }
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected ChannelMismatch")
  }
  try @buffer.from_mid_side(stereo, side) catch {
    @buffer.BufferError::ChannelMismatch(expected~, ..) =>
      @debug.assert_eq(expected, 1)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected ChannelMismatch")
  }
  try @buffer.from_mid_side(mid, stereo) catch {
    @buffer.BufferError::ChannelMismatch(..) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected ChannelMismatch")
  }
  let short = try mono([0.0]) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  try @buffer.from_mid_side(mid, short) catch {
    @buffer.BufferError::FrameMismatch(..) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected FrameMismatch")
  }
  let other_rate = try
    @buffer.AudioBuffer::new([0.0, 0.0], channels=1, sample_rate=44100)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  try @buffer.from_mid_side(mid, other_rate) catch {
    @buffer.BufferError::SampleRateMismatch(..) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected SampleRateMismatch")
  }
}

///|
test "reverse flips frame order" {
  let stereo = try
    @buffer.AudioBuffer::new(
      [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
      channels=2,
      sample_rate=48000,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(stereo.reverse().samples, [5.0, 6.0, 3.0, 4.0, 1.0, 2.0])
  @debug.assert_eq(stereo.reverse().reverse().samples, stereo.samples)
}

///|
test "bench buffer crossfade 2x4096 frames" (b : @bench.T) {
  let a = buf(Array::make(8192, 0.25))
  let c = buf(Array::make(8192, 0.125))
  b.bench(fn() {
    b.keep(
      try
        a.crossfade(c, frames=1024, curve=@buffer.FadeCurve::EqualPower)
      catch {
        _ => a
      } noraise {
        v => v
      },
    )
  })
}

///|
test "bench buffer mid_side 4096 frames" (b : @bench.T) {
  let a = buf(Array::make(8192, 0.25))
  b.bench(fn() {
    b.keep(
      try a.mid_side() catch {
        _ => (a, a)
      } noraise {
        v => v
      },
    )
  })
}

///|
test "bench buffer normalize 4096" (b : @bench.T) {
  let a = buf(Array::make(4096, 0.25))
  b.bench(fn() {
    b.keep(
      try a.normalize(target_peak=1.0) catch {
        _ => a
      } noraise {
        v => v
      },
    )
  })
}
