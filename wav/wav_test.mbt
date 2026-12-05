///|
fn stereo_buffer() -> @buffer.AudioBuffer raise {
  @buffer.AudioBuffer::new(
    [0.0, 0.5, -1.0, 0.25, 1.0, -0.5],
    channels=2,
    sample_rate=44100,
  )
}

///|
test "wav encode layout" {
  let buf = stereo_buffer()
  let bytes = @wav.encode(buf)
  // 44-byte header + 6 samples * 2 bytes.
  @debug.assert_eq(bytes.length(), 56)
  @debug.assert_eq(bytes[0], b'R')
  @debug.assert_eq(bytes[1], b'I')
  @debug.assert_eq(bytes[8], b'W')
  @debug.assert_eq(bytes[36], b'd')
  // First sample 0.0 -> 0x0000; second 0.5 -> 16384 = 0x4000 LE.
  @debug.assert_eq(bytes[44], b'\x00')
  @debug.assert_eq(bytes[45], b'\x00')
  @debug.assert_eq(bytes[46], b'\x00')
  @debug.assert_eq(bytes[47], b'@')
  // Third sample -1.0 -> -32767 = 0x8001 LE.
  @debug.assert_eq(bytes[48], b'\x01')
  @debug.assert_eq(bytes[49], b'\x80')
}

///|
test "wav roundtrip preserves format and quantized samples" {
  let buf = stereo_buffer()
  let back = try @wav.decode(@wav.encode(buf)) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(back.channels, 2)
  @debug.assert_eq(back.sample_rate, 44100)
  @debug.assert_eq(back.frames(), 3)
  for i in 0..<buf.samples.length() {
    let expected = @sample.int16_to_double(
      @sample.double_to_int16(buf.samples[i]),
    )
    assert_true(back.samples[i] == expected)
  }
}

///|
test "wav roundtrip empty buffer" {
  let buf = try
    @buffer.AudioBuffer::new([], channels=1, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let back = try @wav.decode(@wav.encode(buf)) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(back.frames(), 0)
  @debug.assert_eq(back.channels, 1)
}

///|
fn patched(base : Bytes, offset : Int32, values : Array[Byte]) -> Bytes {
  let arr = base.to_array()
  for i, v in values {
    arr[offset + i] = v
  }
  Bytes::from_array(arr[:])
}

///|
test "wav decode errors" {
  try @wav.decode(b"RIFF") catch {
    @wav.WavError::TooShort(length~) => @debug.assert_eq(length, 4)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TooShort")
  }
  let good = @wav.encode(stereo_buffer())
  try @wav.decode(patched(good, 0, [b'X'])) catch {
    @wav.WavError::NotRiff => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NotRiff")
  }
  try @wav.decode(patched(good, 8, [b'X'])) catch {
    @wav.WavError::NotWave => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NotWave")
  }
  // Format tag 3 (float) at offset 20.
  try @wav.decode(patched(good, 20, [b'\x03', b'\x00'])) catch {
    @wav.WavError::UnsupportedFormat(f) => @debug.assert_eq(f, 3)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected UnsupportedFormat")
  }
  // Bits per sample at offset 34.
  try @wav.decode(patched(good, 34, [b'\x08', b'\x00'])) catch {
    @wav.WavError::UnsupportedBits(b) => @debug.assert_eq(b, 8)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected UnsupportedBits")
  }
  // Channels at offset 22.
  try @wav.decode(patched(good, 22, [b'\x00', b'\x00'])) catch {
    @wav.WavError::InvalidChannels(c) => @debug.assert_eq(c, 0)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidChannels")
  }
  // Data size at offset 40: 11 fits the file but is not a whole
  // number of stereo 16-bit frames.
  // 16-bit frames.
  try
    @wav.decode(patched(good, 40, [b'\x0B', b'\x00', b'\x00', b'\x00']))
  catch {
    @wav.WavError::InvalidDataSize(s) => @debug.assert_eq(s, 11)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidDataSize")
  }
  // Data size larger than the actual bytes: truncated chunk.
  try
    @wav.decode(patched(good, 40, [b'\x7F', b'\x00', b'\x00', b'\x00']))
  catch {
    @wav.WavError::TruncatedChunk(name~) => assert_true(name == "data")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk")
  }
}

///|
test "wav decode missing chunks" {
  // A file with only a data chunk.
  let only_data : Bytes = b"RIFF\x10\x00\x00\x00WAVEdata\x04\x00\x00\x00\x00\x00\x00\x00"
  try @wav.decode(only_data) catch {
    @wav.WavError::MissingFmt => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected MissingFmt")
  }
  // A file with only an fmt chunk.
  let only_fmt : Bytes = b"RIFF\x1C\x00\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00\x01\x00\x44\xAC\x00\x00\x88\x58\x01\x00\x02\x00\x10\x00"
  try @wav.decode(only_fmt) catch {
    @wav.WavError::MissingData => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected MissingData")
  }
}

///|
test "wav decode skips unknown chunks and fmt extensions" {
  // Insert an odd-sized LIST chunk (3 payload bytes + 1 pad byte)
  // between fmt and data, by hand.
  let buf = try
    @buffer.AudioBuffer::new([0.5], channels=1, sample_rate=22050)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let good = @wav.encode(buf).to_array()
  let out : Array[Byte] = []
  for i in 0..<36 {
    out.push(good[i])
  }
  // LIST chunk: tag, size 3, payload "abc", pad byte.
  for
    b in (
      [
        b'L', b'I', b'S', b'T', b'\x03', b'\x00', b'\x00', b'\x00', b'a', b'b', b'c',
        b'\x00',
      ] : Array[Byte]) {
    out.push(b)
  }
  for i in 36..<good.length() {
    out.push(good[i])
  }
  let back = try @wav.decode(Bytes::from_array(out[:])) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(back.frames(), 1)
  assert_true(back.samples[0] == 0.5)
}

///|
test "wav decode truncated chunk names" {
  let good = @wav.encode(stereo_buffer())
  // fmt chunk size (offset 16) claiming far more than the file.
  try
    @wav.decode(patched(good, 16, [b'\x7F', b'\x00', b'\x00', b'\x00']))
  catch {
    @wav.WavError::TruncatedChunk(name~) => assert_true(name == "fmt ")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk for fmt")
  }
  // fmt chunk size below the 16-byte minimum.
  try
    @wav.decode(patched(good, 16, [b'\x08', b'\x00', b'\x00', b'\x00']))
  catch {
    @wav.WavError::TruncatedChunk(name~) => assert_true(name == "fmt ")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk for small fmt")
  }
  // A negative-looking data size (0xFFFFFFFF).
  try
    @wav.decode(patched(good, 40, [b'\xFF', b'\xFF', b'\xFF', b'\xFF']))
  catch {
    @wav.WavError::TruncatedChunk(name~) => assert_true(name == "data")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk for huge data")
  }
  // An unknown chunk claiming more than the file holds.
  let buf = try
    @buffer.AudioBuffer::new([0.5], channels=1, sample_rate=22050)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let good2 = @wav.encode(buf).to_array()
  let out : Array[Byte] = []
  for i in 0..<36 {
    out.push(good2[i])
  }
  for
    b in (
      [b'L', b'I', b'S', b'T', b'\x7F', b'\x00', b'\x00', b'\x00'] : Array[Byte]) {
    out.push(b)
  }
  for i in 36..<good2.length() {
    out.push(good2[i])
  }
  try @wav.decode(Bytes::from_array(out[:])) catch {
    @wav.WavError::TruncatedChunk(name~) => assert_true(name == "unknown")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk for unknown")
  }
}

///|
test "bench wav encode 4096 frames stereo" (b : @bench.T) {
  let buffer = try
    @buffer.AudioBuffer::silence(frames=4096, channels=2, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  b.bench(fn() { b.keep(@wav.encode(buffer)) })
}

///|
test "bench wav decode 4096 frames stereo" (b : @bench.T) {
  let buffer = try
    @buffer.AudioBuffer::silence(frames=4096, channels=2, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let bytes = @wav.encode(buffer)
  b.bench(fn() {
    b.keep(
      try @wav.decode(bytes) catch {
        _ => buffer
      } noraise {
        v => v
      },
    )
  })
}
