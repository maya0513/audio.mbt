///|
/// Errors raised by WAV decoding. (Encoding an `AudioBuffer`
/// cannot fail: its format was validated at construction.)
pub(all) suberror WavError {
  TooShort(length~ : Int32)
  NotRiff
  NotWave
  MissingFmt
  MissingData
  TruncatedChunk(name~ : String)
  UnsupportedFormat(Int32)
  UnsupportedBits(Int32)
  InvalidChannels(Int32)
  InvalidDataSize(Int32)
}

///|
fn read_u16le(data : Bytes, offset : Int32) -> Int32 {
  data[offset].to_int() | (data[offset + 1].to_int() << 8)
}

///|
fn read_u32le(data : Bytes, offset : Int32) -> Int32 {
  read_u16le(data, offset) | (read_u16le(data, offset + 2) << 16)
}

///|
fn read_i16le(data : Bytes, offset : Int32) -> Int32 {
  let v = read_u16le(data, offset)
  if v >= 32768 {
    v - 65536
  } else {
    v
  }
}

///|
fn tag_is(data : Bytes, offset : Int32, tag : String) -> Bool {
  let expected : Array[Byte] = []
  for ch in tag {
    expected.push(ch.to_int().to_byte())
  }
  data[offset] == expected[0] &&
  data[offset + 1] == expected[1] &&
  data[offset + 2] == expected[2] &&
  data[offset + 3] == expected[3]
}

///|
fn write_u16le_at(out : Array[Byte], pos : Int32, value : Int32) -> Unit {
  out[pos] = value.to_byte()
  out[pos + 1] = (value >> 8).to_byte()
}

///|
fn write_tag_at(out : Array[Byte], pos : Int32, tag : String) -> Unit {
  let mut i = 0
  for ch in tag {
    out[pos + i] = ch.to_int().to_byte()
    i = i + 1
  }
}

///|
/// Encode a buffer as a 16-bit PCM WAV file (RIFF, little-endian),
/// returned as in-memory bytes. No file IO is involved.
pub fn encode(buffer : @buffer.AudioBuffer) -> Bytes {
  let data_size = buffer.samples.length() * 2
  // The output size is known exactly (44-byte header + data), so
  // it is allocated once and written by position instead of
  // being grown byte by byte.
  let out : Array[Byte] = Array::make(44 + data_size, 0)
  write_tag_at(out, 0, "RIFF")
  write_u16le_at(out, 4, 36 + data_size)
  write_u16le_at(out, 6, (36 + data_size) >> 16)
  write_tag_at(out, 8, "WAVE")
  write_tag_at(out, 12, "fmt ")
  write_u16le_at(out, 16, 16)
  write_u16le_at(out, 18, 0)
  write_u16le_at(out, 20, 1) // PCM
  write_u16le_at(out, 22, buffer.channels)
  write_u16le_at(out, 24, buffer.sample_rate)
  write_u16le_at(out, 26, buffer.sample_rate >> 16)
  let byte_rate = buffer.sample_rate * buffer.channels * 2
  write_u16le_at(out, 28, byte_rate)
  write_u16le_at(out, 30, byte_rate >> 16)
  write_u16le_at(out, 32, buffer.channels * 2) // block align
  write_u16le_at(out, 34, 16) // bits per sample
  write_tag_at(out, 36, "data")
  write_u16le_at(out, 40, data_size)
  write_u16le_at(out, 42, data_size >> 16)
  for i in 0..<buffer.samples.length() {
    let v = @sample.double_to_int16(buffer.samples[i]) & 0xFFFF
    write_u16le_at(out, 44 + i * 2, v)
  }
  Bytes::from_array(out[:])
}

///|
/// Decode a WAV file from in-memory bytes.
///
/// Scope: integer PCM (format 1) at 8, 16, 24 or 32 bits per
/// sample and IEEE float (format 3) at 32 bits, any channel
/// count and sample rate. Chunks other than `fmt ` and `data`
/// are skipped (honouring the RIFF pad byte for odd-sized
/// chunks), and `fmt ` chunks larger than 16 bytes have their
/// extension ignored. WAVE_FORMAT_EXTENSIBLE and compressed
/// formats raise `WavError::UnsupportedFormat` /
/// `UnsupportedBits` instead of decoding. 8-bit samples are
/// unsigned, per the WAV convention; the integer formats use
/// the symmetric full-scale convention of the `sample` package
/// (divisor 2^(bits-1) - 1).
pub fn decode(data : Bytes) -> @buffer.AudioBuffer raise {
  if data.length() < 12 {
    raise WavError::TooShort(length=data.length())
  }
  if !tag_is(data, 0, "RIFF") {
    raise WavError::NotRiff
  }
  if !tag_is(data, 8, "WAVE") {
    raise WavError::NotWave
  }
  let mut fmt : (Int32, Int32, Int32, Int32)? = None
  let mut data_range : (Int32, Int32)? = None
  let mut offset = 12
  while offset + 8 <= data.length() {
    let size = read_u32le(data, offset + 4)
    if size < 0 || offset + 8 + size > data.length() {
      let name = if tag_is(data, offset, "fmt ") {
        "fmt "
      } else if tag_is(data, offset, "data") {
        "data"
      } else {
        "unknown"
      }
      raise WavError::TruncatedChunk(name~)
    }
    if tag_is(data, offset, "fmt ") {
      if size < 16 {
        raise WavError::TruncatedChunk(name="fmt ")
      }
      let format = read_u16le(data, offset + 8)
      let channels = read_u16le(data, offset + 10)
      let sample_rate = read_u32le(data, offset + 12)
      let bits = read_u16le(data, offset + 22)
      fmt = Some((format, channels, sample_rate, bits))
    } else if tag_is(data, offset, "data") {
      data_range = Some((offset + 8, size))
    }
    offset = offset + 8 + size + size % 2
  }
  guard fmt is Some((format, channels, sample_rate, bits)) else {
    raise WavError::MissingFmt
  }
  guard data_range is Some((data_offset, data_size)) else {
    raise WavError::MissingData
  }
  let kind = match format {
    1 =>
      match bits {
        8 => SampleFormat::Pcm8
        16 => SampleFormat::Pcm16
        24 => SampleFormat::Pcm24
        32 => SampleFormat::Pcm32
        _ => raise WavError::UnsupportedBits(bits)
      }
    3 =>
      if bits == 32 {
        SampleFormat::Float32
      } else {
        raise WavError::UnsupportedBits(bits)
      }
    _ => raise WavError::UnsupportedFormat(format)
  }
  if channels <= 0 {
    raise WavError::InvalidChannels(channels)
  }
  let bps = bytes_per_sample(kind)
  if data_size % (bps * channels) != 0 {
    raise WavError::InvalidDataSize(data_size)
  }
  let count = data_size / bps
  let samples : Array[Double] = Array::make(count, 0.0)
  // One loop per format: the dispatch on `kind` is hoisted
  // out of the sample loop, and each loop body is exactly
  // the corresponding branch of the former per-sample
  // `decode_sample` (same operations in the same order).
  match kind {
    Pcm8 =>
      for i in 0..<count {
        samples[i] = (data[data_offset + i].to_int() - 128).to_double() / 127.0
      }
    Pcm16 =>
      for i in 0..<count {
        samples[i] = @sample.int16_to_double(
          read_i16le(data, data_offset + i * 2),
        )
      }
    Pcm24 =>
      for i in 0..<count {
        let off = data_offset + i * 3
        let raw = data[off].to_int() |
          (data[off + 1].to_int() << 8) |
          (data[off + 2].to_int() << 16)
        let signed = if raw >= 8388608 { raw - 16777216 } else { raw }
        samples[i] = signed.to_double() / 8388607.0
      }
    Pcm32 =>
      for i in 0..<count {
        samples[i] = @sample.int32_to_double(
          read_i32le(data, data_offset + i * 4),
        )
      }
    Float32 =>
      for i in 0..<count {
        samples[i] = Float::reinterpret_from_int(
          read_i32le(data, data_offset + i * 4),
        ).to_double()
      }
  }
  @buffer.AudioBuffer::new(samples, channels~, sample_rate~)
}

///|
/// Sample formats `encode_format` can write and `decode` can
/// read. (Plain `encode` is `Pcm16`.)
#derive(Eq, Debug)
pub(all) enum SampleFormat {
  Pcm8
  Pcm16
  Pcm24
  Pcm32
  Float32
}

///|
fn bytes_per_sample(format : SampleFormat) -> Int32 {
  match format {
    Pcm8 => 1
    Pcm16 => 2
    Pcm24 => 3
    Pcm32 | Float32 => 4
  }
}

///|
fn read_i32le(data : Bytes, offset : Int32) -> Int32 {
  read_u32le(data, offset)
}

///|
fn write_u32le_at(out : Array[Byte], pos : Int32, value : Int32) -> Unit {
  write_u16le_at(out, pos, value & 0xFFFF)
  write_u16le_at(out, pos + 2, (value >> 16) & 0xFFFF)
}

///|
fn encode_sample_at(
  out : Array[Byte],
  pos : Int32,
  x : Double,
  kind : SampleFormat,
) -> Unit {
  match kind {
    Pcm8 =>
      out[pos] = ((@sample.clamp_unit(x) * 127.0).round().to_int() + 128).to_byte()
    Pcm16 => write_u16le_at(out, pos, @sample.double_to_int16(x) & 0xFFFF)
    Pcm24 => {
      let v = (@sample.clamp_unit(x) * 8388607.0).round().to_int() & 0xFFFFFF
      out[pos] = v.to_byte()
      out[pos + 1] = (v >> 8).to_byte()
      out[pos + 2] = (v >> 16).to_byte()
    }
    Pcm32 => write_u32le_at(out, pos, @sample.double_to_int32(x))
    Float32 =>
      write_u32le_at(out, pos, Float::reinterpret_as_int(Float::from_double(x)))
  }
}

///|
/// Encode a buffer as a WAV file in the given sample format.
/// `encode_format(buffer, format=Pcm16)` produces exactly the
/// same bytes as `encode(buffer)`.
pub fn encode_format(
  buffer : @buffer.AudioBuffer,
  format~ : SampleFormat,
) -> Bytes {
  let bps = bytes_per_sample(format)
  let data_size = buffer.samples.length() * bps
  let out : Array[Byte] = Array::make(44 + data_size, 0)
  write_tag_at(out, 0, "RIFF")
  write_u32le_at(out, 4, 36 + data_size)
  write_tag_at(out, 8, "WAVE")
  write_tag_at(out, 12, "fmt ")
  write_u32le_at(out, 16, 16)
  write_u16le_at(
    out,
    20,
    match format {
      Float32 => 3
      _ => 1
    },
  )
  write_u16le_at(out, 22, buffer.channels)
  write_u32le_at(out, 24, buffer.sample_rate)
  write_u32le_at(out, 28, buffer.sample_rate * buffer.channels * bps)
  write_u16le_at(out, 32, buffer.channels * bps)
  write_u16le_at(out, 34, bps * 8)
  write_tag_at(out, 36, "data")
  write_u32le_at(out, 40, data_size)
  for i in 0..<buffer.samples.length() {
    encode_sample_at(out, 44 + i * bps, buffer.samples[i], format)
  }
  Bytes::from_array(out[:])
}

///|
/// One loop point set in an `smpl` chunk: raw numbers only
/// (frame positions and counts). What a loop *means* for
/// playback is not this library's concern and is not modelled.
pub struct SmplLoop {
  cue_point_id : Int32
  loop_type : Int32
  start_frame : Int32
  end_frame : Int32
  fraction : Int32
  play_count : Int32
}

///|
/// Create a loop record.
pub fn SmplLoop::new(
  cue_point_id~ : Int32,
  loop_type~ : Int32,
  start_frame~ : Int32,
  end_frame~ : Int32,
  fraction~ : Int32,
  play_count~ : Int32,
) -> SmplLoop {
  { cue_point_id, loop_type, start_frame, end_frame, fraction, play_count, }
}

///|
/// The contents of a WAV `smpl` chunk as raw numeric metadata,
/// deliberately kept separate from `AudioBuffer`: sample
/// period in nanoseconds, MIDI unity note and pitch fraction,
/// SMPTE fields, and the loop records. `sampler_data` is the
/// byte count of the opaque sampler-specific tail; its content
/// is not interpreted (and is written back as zeros).
pub struct SmplMetadata {
  manufacturer : Int32
  product : Int32
  sample_period : Int32
  midi_unity_note : Int32
  midi_pitch_fraction : Int32
  smpte_format : Int32
  smpte_offset : Int32
  sampler_data : Int32
  loops : Array[SmplLoop]
}

///|
/// Create sampler metadata. `sample_period_for(rate)` gives the
/// usual sample-period value for a sample rate.
pub fn SmplMetadata::new(
  manufacturer~ : Int32,
  product~ : Int32,
  sample_period~ : Int32,
  midi_unity_note~ : Int32,
  midi_pitch_fraction~ : Int32,
  smpte_format~ : Int32,
  smpte_offset~ : Int32,
  sampler_data~ : Int32,
  loops~ : Array[SmplLoop],
) -> SmplMetadata {
  {
    manufacturer,
    product,
    sample_period,
    midi_unity_note,
    midi_pitch_fraction,
    smpte_format,
    smpte_offset,
    sampler_data,
    loops,
  }
}

///|
/// The `smpl` sample period (nanoseconds per sample) for a
/// sample rate: 1e9 / rate, rounded.
pub fn sample_period_for(sample_rate : Int32) -> Int32 {
  (1.0e9 / sample_rate.to_double()).round().to_int()
}

///|
fn find_smpl_chunk(data : Bytes) -> (Int32, Int32)? raise {
  let mut offset = 12
  let mut found : (Int32, Int32)? = None
  while offset + 8 <= data.length() {
    let size = read_u32le(data, offset + 4)
    if size < 0 || offset + 8 + size > data.length() {
      let name = if tag_is(data, offset, "smpl") {
        "smpl"
      } else if tag_is(data, offset, "fmt ") {
        "fmt "
      } else if tag_is(data, offset, "data") {
        "data"
      } else {
        "unknown"
      }
      raise WavError::TruncatedChunk(name~)
    }
    if tag_is(data, offset, "smpl") {
      found = Some((offset + 8, size))
    }
    offset = offset + 8 + size + size % 2
  }
  found
}

///|
/// Read the `smpl` chunk of a WAV file as raw numeric
/// metadata. Returns `None` when the file has no `smpl` chunk;
/// a present-but-malformed chunk raises
/// `WavError::TruncatedChunk("smpl")`.
pub fn decode_smpl(data : Bytes) -> SmplMetadata? raise {
  if data.length() < 12 {
    raise WavError::TooShort(length=data.length())
  }
  if !tag_is(data, 0, "RIFF") {
    raise WavError::NotRiff
  }
  if !tag_is(data, 8, "WAVE") {
    raise WavError::NotWave
  }
  match find_smpl_chunk(data) {
    None => None
    Some((offset, size)) => {
      if size < 36 {
        raise WavError::TruncatedChunk(name="smpl")
      }
      let num_loops = read_u32le(data, offset + 28)
      let sampler_bytes = read_u32le(data, offset + 32)
      if num_loops < 0 ||
        sampler_bytes < 0 ||
        num_loops > size / 24 ||
        36 + num_loops * 24 + sampler_bytes > size {
        raise WavError::TruncatedChunk(name="smpl")
      }
      let loops : Array[SmplLoop] = []
      for i in 0..<num_loops {
        let base = offset + 36 + i * 24
        loops.push(
          SmplLoop::new(
            cue_point_id=read_u32le(data, base),
            loop_type=read_u32le(data, base + 4),
            start_frame=read_u32le(data, base + 8),
            end_frame=read_u32le(data, base + 12),
            fraction=read_u32le(data, base + 16),
            play_count=read_u32le(data, base + 20),
          ),
        )
      }
      Some(
        SmplMetadata::new(
          manufacturer=read_u32le(data, offset),
          product=read_u32le(data, offset + 4),
          sample_period=read_u32le(data, offset + 8),
          midi_unity_note=read_u32le(data, offset + 12),
          midi_pitch_fraction=read_u32le(data, offset + 16),
          smpte_format=read_u32le(data, offset + 20),
          smpte_offset=read_u32le(data, offset + 24),
          sampler_data=sampler_bytes,
          loops~,
        ),
      )
    }
  }
}

///|
/// Encode a buffer as PCM16 WAV (as `encode`) with an `smpl`
/// chunk carrying `metadata` inserted before the data chunk.
/// The sampler-data tail is written as zeros of the declared
/// length. A negative `metadata.sampler_data` raises
/// `WavError::InvalidDataSize`.
pub fn encode_smpl(
  buffer : @buffer.AudioBuffer,
  metadata : SmplMetadata,
) -> Bytes raise {
  if metadata.sampler_data < 0 {
    raise WavError::InvalidDataSize(metadata.sampler_data)
  }
  let base_bytes = encode(buffer)
  let base = base_bytes.to_array()
  // Locate the data chunk in the freshly encoded file.
  let mut data_offset = 12
  while !tag_is(base_bytes, data_offset, "data") {
    let size = read_u32le(base_bytes, data_offset + 4)
    data_offset = data_offset + 8 + size + size % 2
  }
  let smpl_size = 36 + metadata.loops.length() * 24 + metadata.sampler_data
  let total = base.length() + 8 + smpl_size + smpl_size % 2
  let out : Array[Byte] = Array::make(total, 0)
  for i in 0..<data_offset {
    out[i] = base[i]
  }
  write_tag_at(out, data_offset, "smpl")
  write_u32le_at(out, data_offset + 4, smpl_size)
  let body = data_offset + 8
  write_u32le_at(out, body, metadata.manufacturer)
  write_u32le_at(out, body + 4, metadata.product)
  write_u32le_at(out, body + 8, metadata.sample_period)
  write_u32le_at(out, body + 12, metadata.midi_unity_note)
  write_u32le_at(out, body + 16, metadata.midi_pitch_fraction)
  write_u32le_at(out, body + 20, metadata.smpte_format)
  write_u32le_at(out, body + 24, metadata.smpte_offset)
  write_u32le_at(out, body + 28, metadata.loops.length())
  write_u32le_at(out, body + 32, metadata.sampler_data)
  for i, lp in metadata.loops {
    let base_pos = body + 36 + i * 24
    write_u32le_at(out, base_pos, lp.cue_point_id)
    write_u32le_at(out, base_pos + 4, lp.loop_type)
    write_u32le_at(out, base_pos + 8, lp.start_frame)
    write_u32le_at(out, base_pos + 12, lp.end_frame)
    write_u32le_at(out, base_pos + 16, lp.fraction)
    write_u32le_at(out, base_pos + 20, lp.play_count)
  }
  let rest = data_offset + 8 + smpl_size + smpl_size % 2
  for i in data_offset..<base.length() {
    out[rest + i - data_offset] = base[i]
  }
  write_u32le_at(out, 4, total - 8)
  Bytes::from_array(out[:])
}
