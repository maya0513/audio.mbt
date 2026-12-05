///|
/// Errors raised by ring buffer construction.
pub(all) suberror RingBufferError {
  InvalidCapacity(Int32)
}

///|
/// Normalize an arbitrary index into `0..<capacity`. Proven:
/// `moon prove` discharges the postcondition for any index whenever
/// the capacity is positive.
pub fn normalize_index(
  index : Int32,
  capacity : Int32,
) -> Int32 where {
  proof_require: capacity > 0,
  proof_ensure: result => normalized_index(result, capacity),
} {
  let r = index % capacity
  if r < 0 {
    r + capacity
  } else {
    r
  }
}

///|
/// A fixed-capacity ring buffer of Double samples. Writes fail
/// softly (`push` returns `false`) when the buffer is full, so the
/// audio path never has to raise.
pub struct RingBuffer {
  data : Array[Double]
  mut head : Int32
  mut len : Int32
}

///|
/// Create a ring buffer with the given fixed capacity.
/// Raises `RingBufferError::InvalidCapacity` for capacity <= 0.
pub fn RingBuffer::new(capacity : Int32) -> RingBuffer raise RingBufferError {
  if capacity <= 0 {
    raise RingBufferError::InvalidCapacity(capacity)
  }
  { data: Array::make(capacity, 0.0), head: 0, len: 0, }
}

///|
/// The fixed capacity.
pub fn RingBuffer::capacity(self : RingBuffer) -> Int32 {
  self.data.length()
}

///|
/// Number of elements currently stored.
pub fn RingBuffer::length(self : RingBuffer) -> Int32 {
  self.len
}

///|
/// Whether the buffer holds no elements.
pub fn RingBuffer::is_empty(self : RingBuffer) -> Bool {
  self.len == 0
}

///|
/// Whether the buffer holds `capacity` elements.
pub fn RingBuffer::is_full(self : RingBuffer) -> Bool {
  self.len == self.data.length()
}

///|
/// Append a value. Returns `false` (and stores nothing) when full.
pub fn RingBuffer::push(self : RingBuffer, value : Double) -> Bool {
  if self.is_full() {
    false
  } else {
    let mut idx = self.head + self.len
    if idx >= self.capacity() {
      idx = idx - self.capacity()
    }
    self.data[idx] = value
    self.len = self.len + 1
    true
  }
}

///|
/// Remove and return the oldest value, or `None` when empty.
pub fn RingBuffer::pop(self : RingBuffer) -> Double? {
  if self.is_empty() {
    None
  } else {
    let value = self.data[self.head]
    if self.head + 1 >= self.capacity() {
      self.head = 0
    } else {
      self.head = self.head + 1
    }
    self.len = self.len - 1
    Some(value)
  }
}

///|
/// Return the oldest value without removing it, or `None` when empty.
pub fn RingBuffer::peek(self : RingBuffer) -> Double? {
  if self.is_empty() {
    None
  } else {
    Some(self.data[self.head])
  }
}

///|
/// Drop all elements, keeping the capacity.
pub fn RingBuffer::clear(self : RingBuffer) -> Unit {
  self.head = 0
  self.len = 0
}

///|
/// Snapshot the stored elements in FIFO order.
pub fn RingBuffer::to_array(self : RingBuffer) -> Array[Double] {
  let out : Array[Double] = []
  for i in 0..<self.len {
    let mut idx = self.head + i
    if idx >= self.capacity() {
      idx = idx - self.capacity()
    }
    out.push(self.data[idx])
  }
  out
}
