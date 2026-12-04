///|
/// Errors raised by buffer construction and combination.
pub(all) suberror BufferError {
  InvalidChannels(Int32)
  InvalidFrames(Int32)
  InvalidSampleRate(Int32)
  LengthNotMultiple(length~ : Int32, channels~ : Int32)
  ChannelMismatch(expected~ : Int32, actual~ : Int32)
  FrameMismatch(expected~ : Int32, actual~ : Int32)
  SampleRateMismatch(expected~ : Int32, actual~ : Int32)
  ChannelOutOfRange(index~ : Int32, channels~ : Int32)
}

///|
/// An in-memory interleaved audio buffer. Samples are laid out
/// frame-major: frame f, channel c lives at `samples[f * channels + c]`.
pub(all) struct AudioBuffer {
  samples : Array[Double]
  channels : Int32
  sample_rate : Int32
}

///|
/// Build a buffer, validating the format. Raises `BufferError` when
/// the channel count or sample rate is not positive, or when the
/// sample count is not a whole number of frames.
pub fn AudioBuffer::new(
  samples : Array[Double],
  channels : Int32,
  sample_rate : Int32,
) -> AudioBuffer raise BufferError {
  if channels <= 0 {
    raise BufferError::InvalidChannels(channels)
  }
  if sample_rate <= 0 {
    raise BufferError::InvalidSampleRate(sample_rate)
  }
  if samples.length() % channels != 0 {
    raise BufferError::LengthNotMultiple(length=samples.length(), channels~)
  }
  { samples, channels, sample_rate, }
}

///|
/// A buffer of silence with the given format and frame count.
pub fn AudioBuffer::silence(
  channels : Int32,
  frames : Int32,
  sample_rate : Int32,
) -> AudioBuffer raise BufferError {
  if frames < 0 {
    raise BufferError::InvalidFrames(frames)
  }
  AudioBuffer::new(Array::make(frames * channels, 0.0), channels, sample_rate)
}

///|
/// Number of frames (samples per channel).
pub fn AudioBuffer::frames(self : AudioBuffer) -> Int32 {
  self.samples.length() / self.channels
}

///|
/// Duration in seconds.
pub fn AudioBuffer::duration_seconds(self : AudioBuffer) -> Double {
  self.frames().to_double() / self.sample_rate.to_double()
}

///|
/// Extract one channel as a planar (mono) array. Raises
/// `BufferError::ChannelOutOfRange` for a bad channel index.
pub fn AudioBuffer::channel(
  self : AudioBuffer,
  index : Int32,
) -> Array[Double] raise BufferError {
  if index < 0 || index >= self.channels {
    raise BufferError::ChannelOutOfRange(index~, channels=self.channels)
  }
  let out : Array[Double] = []
  for f in 0..<self.frames() {
    out.push(self.samples[f * self.channels + index])
  }
  out
}

///|
/// Build an interleaved buffer from planar per-channel arrays.
/// All channels must have the same length.
pub fn from_planar(
  channels_data : Array[Array[Double]],
  sample_rate : Int32,
) -> AudioBuffer raise BufferError {
  if channels_data.is_empty() {
    raise BufferError::InvalidChannels(0)
  }
  let frames = channels_data[0].length()
  for ch in channels_data {
    if ch.length() != frames {
      raise BufferError::FrameMismatch(expected=frames, actual=ch.length())
    }
  }
  let out : Array[Double] = []
  for f in 0..<frames {
    for ch in channels_data {
      out.push(ch[f])
    }
  }
  AudioBuffer::new(out, channels_data.length(), sample_rate)
}

///|
/// Return a new buffer with every sample multiplied by `gain`.
pub fn AudioBuffer::apply_gain(
  self : AudioBuffer,
  gain : Double,
) -> AudioBuffer {
  let out : Array[Double] = []
  for v in self.samples {
    out.push(v * gain)
  }
  { samples: out, channels: self.channels, sample_rate: self.sample_rate, }
}

///|
/// Return a new buffer with every sample clamped to -1.0..=1.0.
pub fn AudioBuffer::clipped(self : AudioBuffer) -> AudioBuffer {
  let out : Array[Double] = []
  for v in self.samples {
    out.push(@sample.clamp_unit(v))
  }
  { samples: out, channels: self.channels, sample_rate: self.sample_rate, }
}

///|
/// Mix two buffers of identical format by sample-wise addition.
pub fn AudioBuffer::mix(
  self : AudioBuffer,
  other : AudioBuffer,
) -> AudioBuffer raise BufferError {
  if other.channels != self.channels {
    raise BufferError::ChannelMismatch(
      expected=self.channels,
      actual=other.channels,
    )
  }
  if other.frames() != self.frames() {
    raise BufferError::FrameMismatch(
      expected=self.frames(),
      actual=other.frames(),
    )
  }
  if other.sample_rate != self.sample_rate {
    raise BufferError::SampleRateMismatch(
      expected=self.sample_rate,
      actual=other.sample_rate,
    )
  }
  let out : Array[Double] = []
  for i in 0..<self.samples.length() {
    out.push(self.samples[i] + other.samples[i])
  }
  { samples: out, channels: self.channels, sample_rate: self.sample_rate, }
}

///|
/// Peak absolute sample value (0.0 for an empty buffer).
pub fn AudioBuffer::peak(self : AudioBuffer) -> Double {
  let mut peak = 0.0
  for v in self.samples {
    if v.abs() > peak {
      peak = v.abs()
    }
  }
  peak
}

///|
/// Root-mean-square level over all samples (0.0 for an empty buffer).
pub fn AudioBuffer::rms(self : AudioBuffer) -> Double {
  if self.samples.is_empty() {
    0.0
  } else {
    let mut sum = 0.0
    for v in self.samples {
      sum = sum + v * v
    }
    (sum / self.samples.length().to_double()).sqrt()
  }
}
