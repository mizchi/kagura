///|
/// Consecutive indices that share all state.
priv struct Batch {
  blend : @gfx.BlendEquation
  /// The source image, or -1 for none.
  image : Int32
  first_index : Int32
  mut count : Int32
}

///|
/// One frame of recorded geometry: x, y, u, v, r, g, b, a per vertex.
priv struct DrawPlan {
  vertices : @buffer.Buffer
  indices : @buffer.Buffer
  mut vertex_count : Int32
  mut index_count : Int32
  batches : Array[Batch]
  /// Commands that could not be drawn since the renderer was created. 3D
  /// meshes are the known case.
  mut skipped : Int32
}

///|
fn DrawPlan::new() -> DrawPlan {
  {
    vertices: Buffer(),
    indices: Buffer(),
    vertex_count: 0,
    index_count: 0,
    batches: [],
    skipped: 0,
  }
}

///|
fn DrawPlan::clear(self : DrawPlan) -> Unit {
  self.vertices.reset()
  self.indices.reset()
  self.vertex_count = 0
  self.index_count = 0
  self.batches.clear()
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
/// Triangles that reference a missing vertex are dropped.
fn DrawPlan::record(
  self : DrawPlan,
  command : @gfx.DrawTrianglesCommand,
) -> Unit {
  // The pipeline only reads x, y, u, v. Any other layout would paint arbitrary
  // triangles over the frame.
  if command.vertex_stride_hint > 0 && command.vertex_stride_hint != 4 {
    self.skipped += 1
    return
  }
  let (data, indices) = if command.vertex_data.length() >= 12 {
    (command.vertex_data, command.indices)
  } else {
    expand_positions(command.vertex_data, command.indices)
  }
  let vertex_count = data.length() / 4
  let first_index = self.index_count
  for triangle in 0..<(indices.length() / 3) {
    let a = indices[triangle * 3]
    let b = indices[triangle * 3 + 1]
    let c = indices[triangle * 3 + 2]
    if @cmp.minimum(a, @cmp.minimum(b, c)) < 0 ||
      @cmp.maximum(a, @cmp.maximum(b, c)) >= vertex_count {
      continue
    }
    self.indices.write_int_le(self.vertex_count + a)
    self.indices.write_int_le(self.vertex_count + b)
    self.indices.write_int_le(self.vertex_count + c)
    self.index_count += 3
  }
  let count = self.index_count - first_index
  if count == 0 {
    return
  }
  let r = color_channel(command.uniform_dwords, 0)
  let g = color_channel(command.uniform_dwords, 1)
  let b = color_channel(command.uniform_dwords, 2)
  let a = color_channel(command.uniform_dwords, 3)
  for i in 0..<vertex_count {
    for j in 0..<4 {
      self.vertices.write_float_le(Float::from_double(data[i * 4 + j]))
    }
    self.vertices.write_float_le(r)
    self.vertices.write_float_le(g)
    self.vertices.write_float_le(b)
    self.vertices.write_float_le(a)
  }
  self.vertex_count += vertex_count
  let blend = command.blend.to_equation()
  let image = match command.src_image_ids {
    [id, ..] => id
    _ => -1
  }
  match self.batches.last() {
    Some(last) if last.image == image &&
      blend_key(last.blend) == blend_key(blend) => last.count += count
    _ => self.batches.push({ blend, image, first_index, count, })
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
