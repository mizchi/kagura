///|
/// Consecutive indices that share all state.
priv struct Batch {
  target : @gfx.ImageHandle
  blend : @gfx.BlendEquation
  /// `None` draws anywhere in the target.
  clip : Clip?
  first_index : Int32
  mut count : Int32
  source : BatchSource
}

///|
/// The part of the target to draw into, in pixels of the command's `dst`. The
/// target can have another size, as when a window was resized.
#derive(Eq)
priv struct Clip {
  left : Int32
  top : Int32
  right : Int32
  bottom : Int32
}

///|
/// Call `f` with the first index, the number of indices and the clip of each
/// region. Each region takes the next indices, as in the CPU rasterizer. Regions
/// that lie outside of the target are left out.
fn each_region(
  command : @gfx.DrawTrianglesCommand,
  f : (Int32, Int32, Clip?) -> Unit,
) -> Unit {
  let mut next = command.index_offset
  if command.dst_regions.is_empty() {
    f(next, command.indices.length() - next, None)
    return
  }
  let { width, height, .. } = command.dst
  for region in command.dst_regions {
    let first = next
    let count = @cmp.maximum(region.index_count, 0)
    next += count
    let left = @cmp.maximum(region.x, 0)
    let top = @cmp.maximum(region.y, 0)
    let right = @cmp.minimum(region.x + region.width, width)
    let bottom = @cmp.minimum(region.y + region.height, height)
    if width <= 0 || height <= 0 {
      // Without a size there is nothing to compare the region to.
      f(first, count, None)
    } else if left == 0 && top == 0 && right == width && bottom == height {
      f(first, count, None)
    } else if left < right && top < bottom {
      f(first, count, Some({ left, top, right, bottom, }))
    }
  }
}

///|
priv enum BatchSource {
  /// 2D commands with the same source image, or -1 for none.
  Flat(Int32)
  /// One command with its own shader.
  Shaded(ShadedDraw)
}

///|
/// Offsets and sizes are bytes. Uniforms are in `DrawPlan.uniforms`.
priv struct ShadedDraw {
  program : Program
  /// Floats per vertex.
  stride : Int32
  geometry : Geometry
  uniform_offset : Int32
  uniform_size : Int32
  images : Array[Int32]
  instances : Int32
}

///|
priv enum Geometry {
  /// Vertices at this offset in `DrawPlan.mesh_vertices`, of this size. The
  /// indices are in `DrawPlan.indices`.
  Recorded(Int32, Int32)
  Static(StaticArray[Double], StaticArray[Int32])
}

///|
/// Vertices that are already in `mesh_vertices`. Holding the array keeps its
/// address from being used again.
priv struct RecordedVertices {
  data : Array[Double]
  offset : Int32
}

///|
#borrow(data)
extern "C" fn array_address(data : Array[Double]) -> UInt64 = "kagura_address"

///|
/// One frame of recorded geometry.
priv struct DrawPlan {
  /// 2D: x, y, u, v, r, g, b, a per vertex.
  vertices : Packed[Float]
  /// Vertices of commands with their own shader, as they came.
  mesh_vertices : Packed[Float]
  /// Shadow and color passes draw the same vertices.
  recorded : Map[UInt64, RecordedVertices]
  uniforms : Packed[Int32]
  /// Of both kinds of vertices, each counted from its own start.
  indices : Packed[Int32]
  mut vertex_count : Int32
  mut index_count : Int32
  batches : Array[Batch]
  /// What the last command draws into is the frame.
  mut screen : Int32
  programs : Programs
  static_geometry : StaticGeometry
  /// Commands that could not be drawn since the renderer was created: broken
  /// geometry or a shader that does not compile.
  mut skipped : Int32
}

///|
fn DrawPlan::new(
  static_geometry~ : StaticGeometry = StaticGeometry::new(),
) -> DrawPlan {
  {
    vertices: Packed::new(),
    mesh_vertices: Packed::new(),
    recorded: Map([]),
    uniforms: Packed::new(),
    indices: Packed::new(),
    vertex_count: 0,
    index_count: 0,
    batches: [],
    screen: 0,
    programs: Programs::new(),
    static_geometry,
    skipped: 0,
  }
}

///|
fn DrawPlan::clear(self : DrawPlan) -> Unit {
  self.vertices.clear()
  self.mesh_vertices.clear()
  self.recorded.clear()
  self.uniforms.clear()
  self.indices.clear()
  self.vertex_count = 0
  self.index_count = 0
  self.batches.clear()
  self.screen = 0
}

///|
/// A channel that is missing or out of range counts as full, as in the CPU
/// rasterizer.
fn color_channel(uniforms : Array[Int32], index : Int32) -> Float {
  match uniforms.get(index) {
    Some(value) if value >= 0 && value <= 255 =>
      Float::from_double(value.to_double() / 255.0)
    _ => 1.0
  }
}

///|
/// Fewer than three `x, y, u, v` vertices means that the data is positions
/// only. Each triangle then gets fixed UVs by corner, so vertices are split.
fn expand_positions(
  positions : Array[Double],
  indices : Array[Int32],
) -> (Array[Double], Array[Int32]) {
  let vertices = []
  let expanded = []
  for i, index in indices {
    let known = index >= 0 && index < positions.length() / 2
    expanded.push(if known { i } else { -1 })
    vertices.push(if known { positions[index * 2] } else { 0.0 })
    vertices.push(if known { positions[index * 2 + 1] } else { 0.0 })
    vertices.push(if i % 3 == 0 { 0.0 } else { 1.0 })
    vertices.push(if i % 3 == 2 { 1.0 } else { 0.0 })
  }
  (vertices, expanded)
}

///|
fn DrawPlan::record(
  self : DrawPlan,
  command : @gfx.DrawTrianglesCommand,
) -> Unit {
  if !command.indices.is_empty() {
    self.screen = command.dst.id
  }
  let program = self.programs.find(command.shader)
  let hint = command.vertex_stride_hint
  if program.is_wgsl {
    let stride = if hint == 0 { program.stride } else { hint }
    if !self.record_shaded(command, program, stride) {
      self.skipped += 1
    }
  } else if hint == 0 || hint == 4 {
    self.record_flat(command)
  } else {
    // The 2D shader only reads x, y, u, v. Any other layout would paint
    // arbitrary triangles over the frame.
    self.skipped += 1
  }
}

///|
/// Uniform buffers can only be bound at multiples of this many bytes.
const UNIFORM_ALIGNMENT = 256

///|
/// False when the geometry is not consistent. Reading past it is not checked
/// on every GPU.
fn DrawPlan::record_shaded(
  self : DrawPlan,
  command : @gfx.DrawTrianglesCommand,
  program : Program,
  stride : Int32,
) -> Bool {
  let data = command.vertex_data
  if data.is_empty() || command.indices.is_empty() {
    return true
  }
  let first = command.index_offset
  let count = if command.dst_regions.is_empty() {
    command.indices.length() - first
  } else {
    command.dst_regions
    .iter()
    .fold(init=0, (sum, region) => sum + @cmp.maximum(region.index_count, 0))
  }
  guard (stride == 4 || stride == 8 || stride == 16) &&
    first >= 0 &&
    count >= 0 &&
    count <= command.indices.length() - first else {
    return false
  }
  if count == 0 {
    return true
  }
  let vertex_count = data.length() / stride
  let (geometry, first_index) = match
    self.static_geometry.find(data, command.indices) {
    Some((vertices, indices)) => {
      guard indices.max_index >= 0 && indices.max_index < vertex_count else {
        return false
      }
      (Static(vertices, indices), first)
    }
    None => {
      let recorded = self.indices.reserve(count, 0)
      let first_index = self.index_count
      for i in 0..<count {
        let index = command.indices[first + i]
        // What was written so far is not counted yet.
        guard index >= 0 && index < vertex_count else { return false }
        recorded[first_index + i] = index
      }
      self.index_count += count
      self.indices.length = self.index_count
      (Recorded(self.record_vertices(data), data.length() * 4), first_index)
    }
  }
  let (uniform_offset, uniform_size) = self.record_uniforms(
    command.uniform_dwords,
  )
  let source = Shaded({
    program,
    stride,
    geometry,
    uniform_offset,
    uniform_size,
    images: command.src_image_ids,
    instances: @cmp.maximum(command.instance_count, 1),
  })
  let blend = command.blend.to_equation()
  each_region(command, (start, count, clip) => {
    if count > 0 {
      self.batches.push({
        target: command.dst,
        blend,
        clip,
        first_index: first_index + start - first,
        count,
        source,
      })
    }
  })
  true
}

///|
/// Returns the offset and the size in bytes, a multiple of 16 and at least 16.
fn DrawPlan::record_uniforms(
  self : DrawPlan,
  dwords : Array[Int32],
) -> (Int32, Int32) {
  let alignment = UNIFORM_ALIGNMENT / 4
  let start = (self.uniforms.length + alignment - 1) / alignment * alignment
  let size = @cmp.maximum((dwords.length() + 3) / 4 * 4, 4)
  let end = start + size
  let data = self.uniforms.reserve(end - self.uniforms.length, 0)
  // The storage still holds the last frame.
  for i in self.uniforms.length..<start {
    data[i] = 0
  }
  for i, value in dwords {
    data[start + i] = value
  }
  for i in (start + dwords.length())..<end {
    data[i] = 0
  }
  self.uniforms.length = end
  (start * 4, size * 4)
}

///|
/// Where the vertices are in `mesh_vertices`.
fn DrawPlan::record_vertices(self : DrawPlan, data : Array[Double]) -> Int32 {
  let address = array_address(data)
  if self.recorded.get(address) is Some(recorded) &&
    physical_equal(recorded.data, data) {
    return recorded.offset
  }
  let offset = self.mesh_vertices.byte_length()
  self.mesh_vertices.append_floats(data)
  self.recorded[address] = { data, offset, }
  offset
}

///|
/// Triangles that reference a missing vertex are dropped.
fn DrawPlan::record_flat(
  self : DrawPlan,
  command : @gfx.DrawTrianglesCommand,
) -> Unit {
  let (data, indices) = if command.vertex_data.length() >= 12 {
    (command.vertex_data, command.indices)
  } else {
    expand_positions(command.vertex_data, command.indices)
  }
  let vertex_count = data.length() / 4
  let first_index = self.index_count
  each_region(command, (start, count, clip) => {
    let first_index = self.index_count
    let end = @cmp.minimum(start + count, indices.length())
    let recorded = self.indices.reserve(@cmp.maximum(count, 0), 0)
    for i = @cmp.maximum(start, 0); i + 2 < end; i = i + 3 {
      let a = indices[i]
      let b = indices[i + 1]
      let c = indices[i + 2]
      if @cmp.minimum(a, @cmp.minimum(b, c)) < 0 ||
        @cmp.maximum(a, @cmp.maximum(b, c)) >= vertex_count {
        continue
      }
      let next = self.index_count
      recorded[next] = self.vertex_count + a
      recorded[next + 1] = self.vertex_count + b
      recorded[next + 2] = self.vertex_count + c
      self.index_count = next + 3
    }
    self.indices.length = self.index_count
    self.push_flat(command, clip, first_index)
  })
  if self.index_count == first_index {
    return
  }
  let r = color_channel(command.uniform_dwords, 0)
  let g = color_channel(command.uniform_dwords, 1)
  let b = color_channel(command.uniform_dwords, 2)
  let a = color_channel(command.uniform_dwords, 3)
  let packed = self.vertices.reserve(vertex_count * 8, 0.0)
  for i in 0..<vertex_count {
    let from = i * 4
    let to = self.vertices.length + i * 8
    packed[to] = Float::from_double(data[from])
    packed[to + 1] = Float::from_double(data[from + 1])
    packed[to + 2] = Float::from_double(data[from + 2])
    packed[to + 3] = Float::from_double(data[from + 3])
    packed[to + 4] = r
    packed[to + 5] = g
    packed[to + 6] = b
    packed[to + 7] = a
  }
  self.vertices.length += vertex_count * 8
  self.vertex_count += vertex_count
}

///|
/// Draw the indices written since `first_index`, with the last batch if that
/// has the same state.
fn DrawPlan::push_flat(
  self : DrawPlan,
  command : @gfx.DrawTrianglesCommand,
  clip : Clip?,
  first_index : Int32,
) -> Unit {
  let count = self.index_count - first_index
  if count == 0 {
    return
  }
  let blend = command.blend.to_equation()
  let image = match command.src_image_ids {
    [id, ..] => id
    _ => -1
  }
  match self.batches.last() {
    Some({ source: Flat(last_image), .. } as last) if last_image == image &&
      last.target.id == command.dst.id &&
      last.clip == clip &&
      blend_key(last.blend) == blend_key(blend) => last.count += count
    _ =>
      self.batches.push({
        target: command.dst,
        blend,
        clip,
        first_index,
        count,
        source: Flat(image),
      })
  }
}

///|
/// `BlendEquation` is not hashable, so pipelines are cached by this number.
fn blend_key(blend : @gfx.BlendEquation) -> Int32 {
  blend.src_factor_rgb.to_int() |
  (blend.dst_factor_rgb.to_int() << 4) |
  (blend.op_rgb.to_int() << 8) |
  (blend.src_factor_alpha.to_int() << 12) |
  (blend.dst_factor_alpha.to_int() << 16) |
  (blend.op_alpha.to_int() << 20)
}
