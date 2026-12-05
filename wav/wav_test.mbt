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
  // Format tag 6 (A-law) at offset 20: still unsupported.
  try @wav.decode(patched(good, 20, [b'\x06', b'\x00'])) catch {
    @wav.WavError::UnsupportedFormat(f) => @debug.assert_eq(f, 6)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected UnsupportedFormat")
  }
  // Bits per sample at offset 34: 12-bit PCM is not supported.
  try @wav.decode(patched(good, 34, [b'\x0C', b'\x00'])) catch {
    @wav.WavError::UnsupportedBits(b) => @debug.assert_eq(b, 12)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected UnsupportedBits")
  }
  // Format 3 with 16 bits is not the supported float layout.
  let float_bad = patched(good, 20, [b'\x03', b'\x00'])
  try @wav.decode(float_bad) catch {
    @wav.WavError::UnsupportedBits(b) => @debug.assert_eq(b, 16)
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

///|
test "wav sample format roundtrips" {
  let values = [0.0, 0.5, -0.5, 1.0, -1.0, 0.25]
  let buf = try
    @buffer.AudioBuffer::new(values, channels=1, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  // Pcm16 via encode_format is byte-identical to encode.
  @debug.assert_eq(
    @wav.encode_format(buf, format=@wav.SampleFormat::Pcm16),
    @wav.encode(buf),
  )
  let cases : Array[(@wav.SampleFormat, Double)] = [
    (@wav.SampleFormat::Pcm8, 0.01),
    (@wav.SampleFormat::Pcm16, 1.0e-4),
    (@wav.SampleFormat::Pcm24, 1.0e-6),
    (@wav.SampleFormat::Pcm32, 1.0e-6),
    (@wav.SampleFormat::Float32, 0.0),
  ]
  for (format, tol) in cases {
    let bytes = @wav.encode_format(buf, format~)
    let back = try @wav.decode(bytes) catch {
      _ => fail("decode failed")
    } noraise {
      v => v
    }
    @debug.assert_eq(back.channels, 1)
    @debug.assert_eq(back.sample_rate, 48000)
    for i in 0..<values.length() {
      assert_true(back.samples[i].is_close(values[i], absolute_tolerance=tol))
    }
  }
  // Header fields of a float file: format tag 3, 32 bits.
  let f32 = @wav.encode_format(buf, format=@wav.SampleFormat::Float32)
  @debug.assert_eq(f32[20].to_int(), 3)
  @debug.assert_eq(f32[34].to_int(), 32)
  // 24-bit stereo keeps the channels apart.
  let stereo = try
    @buffer.AudioBuffer::new(
      [1.0, -1.0, 0.5, -0.5],
      channels=2,
      sample_rate=44100,
    )
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let back = try
    @wav.decode(@wav.encode_format(stereo, format=@wav.SampleFormat::Pcm24))
  catch {
    _ => fail("decode failed")
  } noraise {
    v => v
  }
  for i in 0..<4 {
    assert_true(
      back.samples[i].is_close(stereo.samples[i], absolute_tolerance=1.0e-6),
    )
  }
}

///|
fn sample_metadata() -> @wav.SmplMetadata {
  // Every field carries a distinctive value, so a field-order
  // mix-up in encode or decode cannot round-trip unnoticed.
  @wav.SmplMetadata::new(
    manufacturer=7,
    product=9,
    sample_period=@wav.sample_period_for(48000),
    midi_unity_note=69,
    midi_pitch_fraction=12345,
    smpte_format=25,
    smpte_offset=16909060,
    sampler_data=0,
    loops=[
      @wav.SmplLoop::new(
        cue_point_id=11,
        loop_type=0,
        start_frame=100,
        end_frame=200,
        fraction=777,
        play_count=3,
      ),
      @wav.SmplLoop::new(
        cue_point_id=1,
        loop_type=1,
        start_frame=300,
        end_frame=400,
        fraction=555,
        play_count=5,
      ),
    ],
  )
}

///|
test "wav smpl roundtrip" {
  @debug.assert_eq(@wav.sample_period_for(48000), 20833)
  let buf = stereo_buffer()
  let meta = sample_metadata()
  let bytes = try @wav.encode_smpl(buf, meta) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  // The audio still decodes exactly as the plain encode.
  let back = try @wav.decode(bytes) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  for i in 0..<buf.samples.length() {
    assert_true(
      back.samples[i].is_close(buf.samples[i], absolute_tolerance=1.0e-4),
    )
  }
  // And the metadata comes back field for field.
  let read = try @wav.decode_smpl(bytes) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  match read {
    Some(m) => {
      // Every field of the header and of both loop records.
      @debug.assert_eq(m.manufacturer, meta.manufacturer)
      @debug.assert_eq(m.product, meta.product)
      @debug.assert_eq(m.sample_period, meta.sample_period)
      @debug.assert_eq(m.midi_unity_note, meta.midi_unity_note)
      @debug.assert_eq(m.midi_pitch_fraction, meta.midi_pitch_fraction)
      @debug.assert_eq(m.smpte_format, meta.smpte_format)
      @debug.assert_eq(m.smpte_offset, meta.smpte_offset)
      @debug.assert_eq(m.sampler_data, meta.sampler_data)
      @debug.assert_eq(m.loops.length(), meta.loops.length())
      for i in 0..<meta.loops.length() {
        @debug.assert_eq(m.loops[i].cue_point_id, meta.loops[i].cue_point_id)
        @debug.assert_eq(m.loops[i].loop_type, meta.loops[i].loop_type)
        @debug.assert_eq(m.loops[i].start_frame, meta.loops[i].start_frame)
        @debug.assert_eq(m.loops[i].end_frame, meta.loops[i].end_frame)
        @debug.assert_eq(m.loops[i].fraction, meta.loops[i].fraction)
        @debug.assert_eq(m.loops[i].play_count, meta.loops[i].play_count)
      }
    }
    None => fail("expected Some")
  }
  // A file without an smpl chunk decodes to None.
  let plain = try @wav.decode_smpl(@wav.encode(buf)) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  @debug.assert_eq(plain is None, true)
  // Sampler-data tail: declared length is preserved.
  let with_tail = @wav.SmplMetadata::new(
    manufacturer=1,
    product=2,
    sample_period=20833,
    midi_unity_note=60,
    midi_pitch_fraction=0,
    smpte_format=0,
    smpte_offset=0,
    sampler_data=4,
    loops=[],
  )
  let tail_bytes = try @wav.encode_smpl(buf, with_tail) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let tail_read = try @wav.decode_smpl(tail_bytes) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  match tail_read {
    Some(m) => {
      @debug.assert_eq(m.sampler_data, 4)
      @debug.assert_eq(m.manufacturer, 1)
      @debug.assert_eq(m.loops.length(), 0)
    }
    None => fail("expected Some")
  }
  // Negative sampler data is rejected at encode time.
  let bad = @wav.SmplMetadata::new(
    manufacturer=0,
    product=0,
    sample_period=0,
    midi_unity_note=0,
    midi_pitch_fraction=0,
    smpte_format=0,
    smpte_offset=0,
    sampler_data=-1,
    loops=[],
  )
  try @wav.encode_smpl(buf, bad) catch {
    @wav.WavError::InvalidDataSize(n) => @debug.assert_eq(n, -1)
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected InvalidDataSize")
  }
}

///|
test "wav smpl malformed" {
  let buf = stereo_buffer()
  let bytes = try @wav.encode_smpl(buf, sample_metadata()) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  // A hand-built file whose smpl chunk is shorter than the
  // 36-byte fixed part. (The loop count field of a real file
  // is patched separately below.)
  let tiny : Array[Byte] = []
  for ch in "RIFF" {
    tiny.push(ch.to_int().to_byte())
  }
  tiny.push(b'\x20')
  tiny.push(0)
  tiny.push(0)
  tiny.push(0)
  for ch in "WAVE" {
    tiny.push(ch.to_int().to_byte())
  }
  for ch in "smpl" {
    tiny.push(ch.to_int().to_byte())
  }
  tiny.push(b'\x14')
  tiny.push(0)
  tiny.push(0)
  tiny.push(0)
  for _ in 0..<20 {
    tiny.push(0)
  }
  try @wav.decode_smpl(Bytes::from_array(tiny[:])) catch {
    @wav.WavError::TruncatedChunk(name~) => @debug.assert_eq(name, "smpl")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk")
  }
  // The smpl chunk starts at offset 36 in encode_smpl output;
  // the loop count field is at 36+8+28=72.
  try
    @wav.decode_smpl(patched(bytes, 72, [b'\xFF', b'\xFF', b'\x00', b'\x00']))
  catch {
    @wav.WavError::TruncatedChunk(name~) => @debug.assert_eq(name, "smpl")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk")
  }
  // Header validation matches decode.
  try @wav.decode_smpl(b"RIFF") catch {
    @wav.WavError::TooShort(..) => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TooShort")
  }
  try @wav.decode_smpl(patched(bytes, 0, [b'X'])) catch {
    @wav.WavError::NotRiff => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NotRiff")
  }
  try @wav.decode_smpl(patched(bytes, 8, [b'X'])) catch {
    @wav.WavError::NotWave => ()
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected NotWave")
  }
}

///|
test "wav smpl truncated chunk names" {
  // Hand-built files: RIFF/WAVE header plus one chunk whose
  // declared size runs past the end of the file.
  let build = fn(tag : String) {
    let arr : Array[Byte] = []
    for ch in "RIFF" {
      arr.push(ch.to_int().to_byte())
    }
    arr.push(b'\x20')
    arr.push(0)
    arr.push(0)
    arr.push(0)
    for ch in "WAVE" {
      arr.push(ch.to_int().to_byte())
    }
    for ch in tag {
      arr.push(ch.to_int().to_byte())
    }
    // Declared size 1000, but no payload follows.
    arr.push(b'\xE8')
    arr.push(b'\x03')
    arr.push(0)
    arr.push(0)
    Bytes::from_array(arr[:])
  }
  try @wav.decode_smpl(build("smpl")) catch {
    @wav.WavError::TruncatedChunk(name~) => @debug.assert_eq(name, "smpl")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk")
  }
  try @wav.decode_smpl(build("JUNK")) catch {
    @wav.WavError::TruncatedChunk(name~) => @debug.assert_eq(name, "unknown")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk")
  }
  try @wav.decode_smpl(build("fmt ")) catch {
    @wav.WavError::TruncatedChunk(name~) => @debug.assert_eq(name, "fmt ")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk")
  }
  try @wav.decode_smpl(build("data")) catch {
    @wav.WavError::TruncatedChunk(name~) => @debug.assert_eq(name, "data")
    _ => fail("wrong error")
  } noraise {
    _ => fail("expected TruncatedChunk")
  }
}

///|
test "bench wav decode float32 4096 frames stereo" (b : @bench.T) {
  let buffer = try
    @buffer.AudioBuffer::silence(frames=4096, channels=2, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let bytes = @wav.encode_format(buffer, format=@wav.SampleFormat::Float32)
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

///|
test "bench wav decode pcm24 4096 frames stereo" (b : @bench.T) {
  let buffer = try
    @buffer.AudioBuffer::silence(frames=4096, channels=2, sample_rate=48000)
  catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  let bytes = @wav.encode_format(buffer, format=@wav.SampleFormat::Pcm24)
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

///|
/// Build a minimal mono PCM WAV file (format 1) around a raw
/// sample payload, byte by byte from the RIFF specification.
fn pcm_fixture(bits : Int32, payload : Array[Byte]) -> Bytes {
  let out : Array[Byte] = []
  let push_tag = fn(s : String) -> Unit {
    for ch in s {
      out.push(ch.to_int().to_byte())
    }
  }
  let push_u32le = fn(v : Int32) -> Unit {
    out.push(v.to_byte())
    out.push((v >> 8).to_byte())
    out.push((v >> 16).to_byte())
    out.push((v >> 24).to_byte())
  }
  let push_u16le = fn(v : Int32) -> Unit {
    out.push(v.to_byte())
    out.push((v >> 8).to_byte())
  }
  let bps = bits / 8
  push_tag("RIFF")
  push_u32le(36 + payload.length())
  push_tag("WAVE")
  push_tag("fmt ")
  push_u32le(16)
  push_u16le(1) // PCM
  push_u16le(1) // mono
  push_u32le(48000)
  push_u32le(48000 * bps) // byte rate
  push_u16le(bps) // block align
  push_u16le(bits)
  push_tag("data")
  push_u32le(payload.length())
  for b in payload {
    out.push(b)
  }
  Bytes::from_array(out[:])
}

///|
test "wav decode pcm8 golden bytes" {
  // Hand-written 8-bit payload, decoded by the documented
  // convention (byte - 128) / 127: 0xFF is full scale, the
  // midpoint 0x80 is exactly zero, and one step either side
  // of it is +-1/127. These bytes were not produced by
  // encode_format, so a convention error shared by encode
  // and decode cannot hide.
  let bytes = pcm_fixture(8, [b'\xFF', b'\x00', b'\x80', b'\x81', b'\x7F'])
  let back = try @wav.decode(bytes) catch {
    _ => fail("decode failed")
  } noraise {
    v => v
  }
  @debug.assert_eq(back.channels, 1)
  @debug.assert_eq(back.sample_rate, 48000)
  @debug.assert_eq(back.samples.length(), 5)
  assert_true(back.samples[0] == 1.0)
  assert_true(
    back.samples[1].is_close(-1.0078740157480315, absolute_tolerance=1.0e-12),
  )
  assert_true(back.samples[2] == 0.0)
  assert_true(
    back.samples[3].is_close(0.007874015748031496, absolute_tolerance=1.0e-12),
  )
  assert_true(
    back.samples[4].is_close(-0.007874015748031496, absolute_tolerance=1.0e-12),
  )
}

///|
test "wav decode pcm24 golden bytes" {
  // Hand-written 24-bit little-endian payload, decoded as
  // signed / 8388607: the maximum is exactly 1.0, the minimum
  // (0x800000) is -8388608/8388607, and one LSB is
  // 1/8388607 (in both directions: 0x000001 and 0xFFFFFF).
  let bytes = pcm_fixture(24, [
    b'\xFF', b'\xFF', b'\x7F', // 8388607 -> 1.0
     b'\x00', b'\x00', b'\x80', // -8388608
     b'\x01', b'\x00', b'\x00', // 1
     b'\xFF', b'\xFF', b'\xFF', // -1
     b'\x00', b'\x00', b'\x00', // 0
  ])
  let back = try @wav.decode(bytes) catch {
    _ => fail("decode failed")
  } noraise {
    v => v
  }
  @debug.assert_eq(back.samples.length(), 5)
  assert_true(back.samples[0] == 1.0)
  assert_true(
    back.samples[1].is_close(-1.0000001192093038, absolute_tolerance=1.0e-12),
  )
  assert_true(
    back.samples[2].is_close(1.1920930376163766e-07, absolute_tolerance=1.0e-15),
  )
  assert_true(
    back.samples[3].is_close(
      -1.1920930376163766e-07,
      absolute_tolerance=1.0e-15,
    ),
  )
  assert_true(back.samples[4] == 0.0)
}
