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
/// Decode a 16-bit PCM WAV file from in-memory bytes.
///
/// Scope: integer PCM (format 1) at 16 bits per sample, any
/// channel count and sample rate. Chunks other than `fmt ` and
/// `data` are skipped (honouring the RIFF pad byte for odd-sized
/// chunks), and `fmt ` chunks larger than 16 bytes have their
/// extension ignored. Float WAV, 8/24/32-bit PCM, WAVE_FORMAT_EXTENSIBLE
/// and compressed formats raise `WavError::UnsupportedFormat` /
/// `UnsupportedBits` instead of decoding.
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
  if format != 1 {
    raise WavError::UnsupportedFormat(format)
  }
  if bits != 16 {
    raise WavError::UnsupportedBits(bits)
  }
  if channels <= 0 {
    raise WavError::InvalidChannels(channels)
  }
  if data_size % (2 * channels) != 0 {
    raise WavError::InvalidDataSize(data_size)
  }
  let count = data_size / 2
  let samples : Array[Double] = Array::make(count, 0.0)
  for i in 0..<count {
    samples[i] = @sample.int16_to_double(read_i16le(data, data_offset + i * 2))
  }
  @buffer.AudioBuffer::new(samples, channels~, sample_rate~)
}
