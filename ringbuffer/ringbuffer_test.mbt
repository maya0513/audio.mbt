///|
test "normalize_index" {
  @debug.assert_eq(@ringbuffer.normalize_index(0, 4), 0)
  @debug.assert_eq(@ringbuffer.normalize_index(5, 4), 1)
  @debug.assert_eq(@ringbuffer.normalize_index(-1, 4), 3)
  @debug.assert_eq(@ringbuffer.normalize_index(-8, 4), 0)
  @debug.assert_eq(@ringbuffer.normalize_index(7, 1), 0)
}

///|
test "new validation" {
  try @ringbuffer.RingBuffer::new(0) catch {
    @ringbuffer.RingBufferError::InvalidCapacity(c) => @debug.assert_eq(c, 0)
  } noraise {
    _ => fail("expected InvalidCapacity")
  }
  try @ringbuffer.RingBuffer::new(-3) catch {
    @ringbuffer.RingBufferError::InvalidCapacity(c) => @debug.assert_eq(c, -3)
  } noraise {
    _ => fail("expected InvalidCapacity")
  }
}

///|
test "push pop peek" {
  let rb = try @ringbuffer.RingBuffer::new(3) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  assert_true(rb.is_empty())
  assert_true(!rb.is_full())
  @debug.assert_eq(rb.capacity(), 3)
  @debug.assert_eq(rb.length(), 0)
  assert_true(rb.peek() is None)
  assert_true(rb.pop() is None)
  assert_true(rb.push(1.0))
  assert_true(rb.push(2.0))
  assert_true(rb.peek() == Some(1.0))
  assert_true(rb.push(3.0))
  assert_true(rb.is_full())
  assert_true(!rb.push(4.0))
  @debug.assert_eq(rb.to_array(), [1.0, 2.0, 3.0])
  assert_true(rb.pop() == Some(1.0))
  assert_true(rb.push(4.0))
  @debug.assert_eq(rb.to_array(), [2.0, 3.0, 4.0])
  assert_true(rb.pop() == Some(2.0))
  assert_true(rb.pop() == Some(3.0))
  assert_true(rb.pop() == Some(4.0))
  assert_true(rb.is_empty())
}

///|
test "clear" {
  let rb = try @ringbuffer.RingBuffer::new(2) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  ignore(rb.push(9.0))
  rb.clear()
  assert_true(rb.is_empty())
  @debug.assert_eq(rb.length(), 0)
  @debug.assert_eq(rb.to_array(), [])
  assert_true(rb.push(5.0))
  @debug.assert_eq(rb.to_array(), [5.0])
}

///|
test "bench ringbuffer push/pop 4096" (b : @bench.T) {
  let rb = try @ringbuffer.RingBuffer::new(4096) catch {
    _ => fail("unexpected")
  } noraise {
    v => v
  }
  b.bench(fn() {
    let mut acc = 0.0
    for i in 0..<4096 {
      ignore(rb.push(i.to_double()))
    }
    for _ in 0..<4096 {
      match rb.pop() {
        Some(v) => acc = acc + v
        None => ()
      }
    }
    b.keep(acc)
  })
}
