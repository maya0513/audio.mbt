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
