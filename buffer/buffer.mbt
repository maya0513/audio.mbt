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
  InvalidPeakTarget(Double)
  InvalidThreshold(Double)
}

///|
/// An in-memory interleaved audio buffer. Samples are laid out
/// frame-major: frame f, channel c lives at `samples[f * channels + c]`.
pub struct AudioBuffer {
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
  channels~ : Int32,
  sample_rate~ : Int32,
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
  channels~ : Int32,
  frames~ : Int32,
  sample_rate~ : Int32,
) -> AudioBuffer raise BufferError {
  if frames < 0 {
    raise BufferError::InvalidFrames(frames)
  }
  AudioBuffer::new(Array::make(frames * channels, 0.0), channels~, sample_rate~)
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
  planar : Array[Array[Double]],
  sample_rate~ : Int32,
) -> AudioBuffer raise BufferError {
  if planar.is_empty() {
    raise BufferError::InvalidChannels(0)
  }
  let frames = planar[0].length()
  for ch in planar {
    if ch.length() != frames {
      raise BufferError::FrameMismatch(expected=frames, actual=ch.length())
    }
  }
  let out : Array[Double] = []
  for f in 0..<frames {
    for ch in planar {
      out.push(ch[f])
    }
  }
  AudioBuffer::new(out, channels=planar.length(), sample_rate~)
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

///|
/// Fade curve shapes for `fade_in`, `fade_out` and `crossfade`.
#derive(Eq, Debug)
pub(all) enum FadeCurve {
  Linear
  EqualPower
}

///|
fn fade_up(curve : FadeCurve, t : Double) -> Double {
  match curve {
    Linear => t
    EqualPower => @math.sin(t * @math.PI / 2.0)
  }
}

///|
fn fade_down(curve : FadeCurve, t : Double) -> Double {
  match curve {
    Linear => 1.0 - t
    EqualPower => @math.cos(t * @math.PI / 2.0)
  }
}

///|
/// Return a copy scaled so the peak absolute sample equals
/// `target_peak`. A silent buffer is returned unchanged (there
/// is no finite gain that normalises it). This is scaling to
/// an explicit numeric target only; no loudness standard is
/// involved.
pub fn AudioBuffer::normalize(
  self : AudioBuffer,
  target_peak~ : Double,
) -> AudioBuffer raise BufferError {
  if target_peak < 0.0 || target_peak.is_nan() {
    raise BufferError::InvalidPeakTarget(target_peak)
  }
  let peak = self.peak()
  if peak == 0.0 {
    {
      samples: self.samples.copy(),
      channels: self.channels,
      sample_rate: self.sample_rate,
    }
  } else {
    self.apply_gain(target_peak / peak)
  }
}

///|
/// Return a copy faded in over the first `frames` frames
/// (clamped to the buffer length). The gain at faded frame `i`
/// is the curve evaluated at `i / frames`, so the first frame
/// is silent and full gain is reached after the fade.
pub fn AudioBuffer::fade_in(
  self : AudioBuffer,
  frames~ : Int32,
  curve~ : FadeCurve,
) -> AudioBuffer raise BufferError {
  if frames < 0 {
    raise BufferError::InvalidFrames(frames)
  }
  let total = self.frames()
  let span = if frames < total { frames } else { total }
  let out : Array[Double] = Array::make(self.samples.length(), 0.0)
  for f in 0..<total {
    let gain = if span == 0 || f >= span {
      1.0
    } else {
      fade_up(curve, f.to_double() / span.to_double())
    }
    for c in 0..<self.channels {
      out[f * self.channels + c] = self.samples[f * self.channels + c] * gain
    }
  }
  { samples: out, channels: self.channels, sample_rate: self.sample_rate, }
}

///|
/// Return a copy faded out over the last `frames` frames
/// (clamped to the buffer length), mirroring `fade_in`: the
/// last frame is silent.
pub fn AudioBuffer::fade_out(
  self : AudioBuffer,
  frames~ : Int32,
  curve~ : FadeCurve,
) -> AudioBuffer raise BufferError {
  if frames < 0 {
    raise BufferError::InvalidFrames(frames)
  }
  let total = self.frames()
  let span = if frames < total { frames } else { total }
  let out : Array[Double] = Array::make(self.samples.length(), 0.0)
  for f in 0..<total {
    let gain = if span == 0 || f < total - span {
      1.0
    } else {
      let i = f - (total - span)
      fade_up(curve, (span - 1 - i).to_double() / span.to_double())
    }
    for c in 0..<self.channels {
      out[f * self.channels + c] = self.samples[f * self.channels + c] * gain
    }
  }
  { samples: out, channels: self.channels, sample_rate: self.sample_rate, }
}

///|
fn AudioBuffer::frame_is_silent(
  self : AudioBuffer,
  frame : Int32,
  threshold : Double,
) -> Bool {
  for c in 0..<self.channels {
    if self.samples[frame * self.channels + c].abs() > threshold {
      return false
    }
  }
  true
}

///|
fn check_threshold(threshold : Double) -> Unit raise BufferError {
  if threshold < 0.0 || threshold.is_nan() {
    raise BufferError::InvalidThreshold(threshold)
  }
}

///|
/// Number of leading frames whose channels all stay within
/// `threshold` (absolute value).
pub fn AudioBuffer::leading_silence_frames(
  self : AudioBuffer,
  threshold~ : Double,
) -> Int32 raise BufferError {
  check_threshold(threshold)
  let mut count = 0
  while count < self.frames() && self.frame_is_silent(count, threshold) {
    count = count + 1
  }
  count
}

///|
/// Number of trailing silent frames; see
/// `leading_silence_frames`.
pub fn AudioBuffer::trailing_silence_frames(
  self : AudioBuffer,
  threshold~ : Double,
) -> Int32 raise BufferError {
  check_threshold(threshold)
  let mut count = 0
  while count < self.frames() &&
        self.frame_is_silent(self.frames() - 1 - count, threshold) {
    count = count + 1
  }
  count
}

///|
/// Return a copy with leading and trailing silent frames (per
/// `leading_silence_frames`) removed. An all-silent buffer
/// becomes an empty buffer of the same format. The decision is
/// purely the threshold comparison: no content judgement.
pub fn AudioBuffer::trim_silence(
  self : AudioBuffer,
  threshold~ : Double,
) -> AudioBuffer raise BufferError {
  let lead = self.leading_silence_frames(threshold~)
  let trail = self.trailing_silence_frames(threshold~)
  let keep = self.frames() - lead - trail
  if keep <= 0 {
    AudioBuffer::new([], channels=self.channels, sample_rate=self.sample_rate)
  } else {
    let out : Array[Double] = Array::make(keep * self.channels, 0.0)
    for i in 0..<(keep * self.channels) {
      out[i] = self.samples[lead * self.channels + i]
    }
    { samples: out, channels: self.channels, sample_rate: self.sample_rate, }
  }
}

///|
/// Crossfade into `other` over `frames` frames: the result has
/// `self.frames() + other.frames() - frames` frames, with the
/// overlap region mixed by the fade curves. Both buffers must
/// share format, and `frames` must not exceed either length.
pub fn AudioBuffer::crossfade(
  self : AudioBuffer,
  other : AudioBuffer,
  frames~ : Int32,
  curve~ : FadeCurve,
) -> AudioBuffer raise BufferError {
  if other.channels != self.channels {
    raise BufferError::ChannelMismatch(
      expected=self.channels,
      actual=other.channels,
    )
  }
  if other.sample_rate != self.sample_rate {
    raise BufferError::SampleRateMismatch(
      expected=self.sample_rate,
      actual=other.sample_rate,
    )
  }
  if frames < 0 {
    raise BufferError::InvalidFrames(frames)
  }
  let limit = if self.frames() < other.frames() {
    self.frames()
  } else {
    other.frames()
  }
  if frames > limit {
    raise BufferError::FrameMismatch(expected=limit, actual=frames)
  }
  let channels = self.channels
  let self_frames = self.frames()
  let other_frames = other.frames()
  let total = self_frames + other_frames - frames
  let out : Array[Double] = Array::make(total * channels, 0.0)
  // Region-wise loops: every output sample is computed by the
  // same expression as the previous branch-per-sample form,
  // but the fade gains are evaluated once per frame instead
  // of once per channel, the branch is hoisted out of the
  // sample loop, and `frames()` is not recomputed per sample.
  let head = (self_frames - frames) * channels
  for idx in 0..<head {
    out[idx] = self.samples[idx]
  }
  for i in 0..<frames {
    let t = i.to_double() / frames.to_double()
    let down = fade_down(curve, t)
    let up = fade_up(curve, t)
    let self_base = head + i * channels
    let other_base = i * channels
    for c in 0..<channels {
      out[self_base + c] = self.samples[self_base + c] * down +
        other.samples[other_base + c] * up
    }
  }
  let tail_src = frames * channels
  let tail_len = (other_frames - frames) * channels
  for j in 0..<tail_len {
    out[self_frames * channels + j] = other.samples[tail_src + j]
  }
  { samples: out, channels: self.channels, sample_rate: self.sample_rate, }
}

///|
/// Split a stereo buffer into its mid (mono sum / 2) and side
/// (mono difference / 2) signals, each a mono buffer. Raises
/// `BufferError::ChannelMismatch` unless the buffer is stereo.
pub fn AudioBuffer::mid_side(
  self : AudioBuffer,
) -> (AudioBuffer, AudioBuffer) raise BufferError {
  if self.channels != 2 {
    raise BufferError::ChannelMismatch(expected=2, actual=self.channels)
  }
  let frames = self.frames()
  let mid : Array[Double] = Array::make(frames, 0.0)
  let side : Array[Double] = Array::make(frames, 0.0)
  for f in 0..<frames {
    let l = self.samples[f * 2]
    let r = self.samples[f * 2 + 1]
    mid[f] = (l + r) / 2.0
    side[f] = (l - r) / 2.0
  }
  (
    { samples: mid, channels: 1, sample_rate: self.sample_rate, },
    { samples: side, channels: 1, sample_rate: self.sample_rate, },
  )
}

///|
/// Combine mono mid and side signals back into a stereo
/// buffer: `L = mid + side`, `R = mid - side`. The exact
/// inverse of `AudioBuffer::mid_side`.
pub fn from_mid_side(
  mid : AudioBuffer,
  side : AudioBuffer,
) -> AudioBuffer raise BufferError {
  if mid.channels != 1 {
    raise BufferError::ChannelMismatch(expected=1, actual=mid.channels)
  }
  if side.channels != 1 {
    raise BufferError::ChannelMismatch(expected=1, actual=side.channels)
  }
  if side.frames() != mid.frames() {
    raise BufferError::FrameMismatch(
      expected=mid.frames(),
      actual=side.frames(),
    )
  }
  if side.sample_rate != mid.sample_rate {
    raise BufferError::SampleRateMismatch(
      expected=mid.sample_rate,
      actual=side.sample_rate,
    )
  }
  let frames = mid.frames()
  let out : Array[Double] = Array::make(frames * 2, 0.0)
  for f in 0..<frames {
    out[f * 2] = mid.samples[f] + side.samples[f]
    out[f * 2 + 1] = mid.samples[f] - side.samples[f]
  }
  { samples: out, channels: 2, sample_rate: mid.sample_rate, }
}

///|
/// Return a copy with the frame order reversed (channels stay
/// together within each frame).
pub fn AudioBuffer::reverse(self : AudioBuffer) -> AudioBuffer {
  let frames = self.frames()
  let out : Array[Double] = Array::make(self.samples.length(), 0.0)
  for f in 0..<frames {
    for c in 0..<self.channels {
      out[f * self.channels + c] = self.samples[(frames - 1 - f) * self.channels +
        c]
    }
  }
  { samples: out, channels: self.channels, sample_rate: self.sample_rate, }
}
