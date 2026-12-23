///|
#borrow(data)
extern "C" fn index_array_address(data : Array[Int32]) -> UInt64 = "kagura_index_address"

///|
#borrow(data)
extern "C" fn array_owners(data : Array[Double]) -> Int32 = "kagura_owners"

///|
#borrow(data)
extern "C" fn index_array_owners(data : Array[Int32]) -> Int32 = "kagura_index_owners"

///|
/// An array that does not change, so that its GPU copy can be used again.
/// Holding the array keeps its address from being used by another one.
priv struct StaticArray[T] {
  data : Array[T]
  /// The largest index, or -1 when one is negative. 0 for vertices.
  max_index : Int32
  /// Created by the first frame that draws it.
  mut buffer : @wgpu.Buffer?
}

///|
fn[T] StaticArray::release(self : StaticArray[T]) -> Unit {
  if self.buffer is Some(buffer) {
    buffer.release()
    self.buffer = None
  }
}

///|
/// Meshes that games registered, by the address of their arrays. Like the
/// images they live outside the renderer. Once a game drops an array, `sweep`
/// drops it here too.
priv struct StaticGeometry {
  vertices : Map[UInt64, StaticArray[Double]]
  indices : Map[UInt64, StaticArray[Int32]]
}

///|
fn StaticGeometry::new() -> StaticGeometry {
  { vertices: Map([]), indices: Map([]), }
}

///|
/// Registering the same arrays again costs two lookups.
fn StaticGeometry::register(
  self : StaticGeometry,
  vertices : Array[Double],
  indices : Array[Int32],
) -> Unit {
  let address = array_address(vertices)
  if !self.vertices.contains(address) {
    self.vertices[address] = { data: vertices, max_index: 0, buffer: None, }
  }
  let address = index_array_address(indices)
  if !self.indices.contains(address) {
    let mut max_index = 0
    for index in indices {
      if index < 0 {
        max_index = -1
        break
      }
      max_index = @cmp.maximum(max_index, index)
    }
    self.indices[address] = { data: indices, max_index, buffer: None, }
  }
}

///|
/// The registered arrays of a command, when both are.
fn StaticGeometry::find(
  self : StaticGeometry,
  vertices : Array[Double],
  indices : Array[Int32],
) -> (StaticArray[Double], StaticArray[Int32])? {
  guard self.vertices.get(array_address(vertices)) is Some(vertices) &&
    self.indices.get(index_array_address(indices)) is Some(indices) else {
    return None
  }
  Some((vertices, indices))
}

///|
/// Forget the arrays that nothing else refers to.
fn StaticGeometry::sweep(self : StaticGeometry) -> Unit {
  self.vertices.retain((_, array) => {
    let used = array_owners(array.data) > 1
    if !used {
      array.release()
    }
    used
  })
  self.indices.retain((_, array) => {
    let used = index_array_owners(array.data) > 1
    if !used {
      array.release()
    }
    used
  })
}

///|
/// The GPU copies belong to a device; the next one makes its own.
fn StaticGeometry::release_buffers(self : StaticGeometry) -> Unit {
  for _, array in self.vertices {
    array.release()
  }
  for _, array in self.indices {
    array.release()
  }
}

///|
/// The GPU copy of an array, whose elements `write` turns into bytes.
fn[T] Renderer::static_buffer(
  self : Renderer,
  array : StaticArray[T],
  usage : UInt64,
  write : (@buffer.Buffer, T) -> Unit,
) -> BufferPart raise {
  let size = array.data.length().to_uint64() * 4UL
  if array.buffer is Some(buffer) {
    return { buffer, offset: 0UL, size, }
  }
  let bytes = Buffer(capacity=array.data.length() * 4)
  for value in array.data {
    write(bytes, value)
  }
  check_buffer_size(self.device, "a mesh", size) |> ignore
  let buffer = self.device.create_buffer(
    size~,
    usage=@wgpu.BufferUsage::from_u64(usage | @wgpu.BUFFER_USAGE_COPY_DST),
  )
  self.queue.write_buffer(buffer, 0UL, bytes.to_bytes())
  array.buffer = Some(buffer)
  { buffer, offset: 0UL, size, }
}

///|
fn Renderer::static_buffers(
  self : Renderer,
  vertices : StaticArray[Double],
  indices : StaticArray[Int32],
) -> (BufferPart, BufferPart) raise {
  (
    self.static_buffer(vertices, @wgpu.BUFFER_USAGE_VERTEX, (bytes, value) => {
      bytes.write_float_le(Float::from_double(value))
    }),
    self.static_buffer(indices, @wgpu.BUFFER_USAGE_INDEX, (bytes, value) => {
      bytes.write_int_le(value)
    }),
  )
}
