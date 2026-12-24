///|
/// Numbers of 4 bytes each, stored as the GPU reads them. The storage is used
/// again for the next frame and goes to the GPU without a copy.
priv struct Packed[T] {
  mut data : FixedArray[T]
  mut length : Int32
}

///|
fn[T] Packed::new() -> Packed[T] {
  { data: [], length: 0, }
}

///|
fn[T] Packed::clear(self : Packed[T]) -> Unit {
  self.length = 0
}

///|
fn[T] Packed::byte_length(self : Packed[T]) -> Int32 {
  self.length * 4
}

///|
/// Make room for `count` more numbers and return the storage. Write them from
/// `length` on, then add what was written to `length`.
fn[T] Packed::reserve(
  self : Packed[T],
  count : Int32,
  zero : T,
) -> FixedArray[T] {
  let required = self.length + count
  if required > self.data.length() {
    let data = FixedArray::make(
      @cmp.maximum(required, self.data.length() * 2),
      zero,
    )
    self.data.blit_to(data, len=self.length)
    self.data = data
  }
  self.data
}

///|
fn Packed::append_floats(self : Packed[Float], values : Array[Double]) -> Unit {
  let data = self.reserve(values.length(), 0.0)
  let start = self.length
  for i, value in values {
    data[start + i] = Float::from_double(value)
  }
  self.length = start + values.length()
}

///|
/// The same object seen as bytes. Its length is not the number of bytes, so
/// only pass it on together with a size.
#owned(data)
extern "C" fn float_bytes(data : FixedArray[Float]) -> Bytes = "kagura_float_bytes"

///|
#owned(data)
extern "C" fn int_bytes(data : FixedArray[Int32]) -> Bytes = "kagura_int_bytes"
