///|
/// One frame of recorded 2D geometry, laid out exactly as
/// `moonbit_stage_draw_plan` in `wgpu_native_stub.c` reads it. The whole frame
/// crosses the FFI in one call, and the buffers grow with the scene, so there
/// is no triangle limit and no per-triangle call.
priv struct DrawPlan {
  /// x, y, u, v, r, g, b, a
  mut vertices : FixedArray[Float]
  mut vertex_count : Int32
  mut indices : FixedArray[Int32]
  mut index_count : Int32
  /// kind, first_index, count, texture_seed, blend_key, dst_image_id
  mut batches : FixedArray[Int32]
  mut batch_count : Int32
}

///|
let plan_vertex_floats : Int32 = 8

///|
let plan_batch_ints : Int32 = 6

///|
/// No vertices were supplied: draw the built-in triangle `count` times.
let plan_batch_builtin : Int32 = 0

///|
/// Indexed geometry: `count` is the number of indices.
let plan_batch_geometry : Int32 = 1

///|
/// `BlendMode::Alpha`: src-alpha / one-minus-src-alpha for color,
/// one / one-minus-src-alpha for alpha.
let plan_blend_key_alpha : Int32 = build_blend_key(2, 3, 0, 1, 3, 0)

///|
fn DrawPlan::new() -> DrawPlan {
  {
    vertices: [],
    vertex_count: 0,
    indices: [],
    index_count: 0,
    batches: [],
    batch_count: 0,
  }
}

///|
/// Drop the recorded frame but keep the storage for the next one.
fn DrawPlan::clear(self : DrawPlan) -> Unit {
  self.vertex_count = 0
  self.index_count = 0
  self.batch_count = 0
}

///|
fn[T] grow_plan_storage(
  storage : FixedArray[T],
  used : Int32,
  required : Int32,
  zero : T,
) -> FixedArray[T] {
  if required <= storage.length() {
    return storage
  }
  let mut capacity = if storage.length() == 0 { 256 } else { storage.length() }
  while capacity < required {
    capacity = capacity * 2
  }
  let grown = FixedArray::make(capacity, zero)
  storage.blit_to(grown, len=used)
  grown
}

///|
fn DrawPlan::reserve_geometry(
  self : DrawPlan,
  extra_vertices : Int32,
  extra_indices : Int32,
) -> Unit {
  self.vertices = grow_plan_storage(
    self.vertices,
    self.vertex_count * plan_vertex_floats,
    (self.vertex_count + extra_vertices) * plan_vertex_floats,
    Float::from_int(0),
  )
  self.indices = grow_plan_storage(
    self.indices,
    self.index_count,
    self.index_count + extra_indices,
    0,
  )
}

///|
fn DrawPlan::push_builtin_batch(self : DrawPlan, draw_calls : Int32) -> Unit {
  let base = self.batch_count * plan_batch_ints
  self.batches = grow_plan_storage(
    self.batches,
    base,
    base + plan_batch_ints,
    0,
  )
  self.batches[base] = plan_batch_builtin
  self.batches[base + 1] = self.index_count
  self.batches[base + 2] = if draw_calls <= 0 { 1 } else { draw_calls }
  self.batches[base + 3] = 0
  self.batches[base + 4] = plan_blend_key_alpha
  // Every command lands on the screen: the hook has no way to tell the frame
  // image from an intermediate target yet.
  self.batches[base + 5] = 0
  self.batch_count = self.batch_count + 1
}

///|
/// How many triangles the last batch draws.
fn DrawPlan::last_batch_repeat(self : DrawPlan) -> Int32 {
  let base = (self.batch_count - 1) * plan_batch_ints
  let count = self.batches[base + 2]
  if self.batches[base] == plan_batch_builtin {
    count
  } else {
    count / 3
  }
}

///|
/// Point the last batch at geometry appended from `first_index` on.
fn DrawPlan::set_last_batch_geometry(
  self : DrawPlan,
  first_index : Int32,
  texture_seed : Int32,
  blend_key : Int32,
) -> Unit {
  let base = (self.batch_count - 1) * plan_batch_ints
  self.batches[base] = plan_batch_geometry
  self.batches[base + 1] = first_index
  self.batches[base + 2] = self.index_count - first_index
  self.batches[base + 3] = texture_seed
  self.batches[base + 4] = blend_key
}

///|
fn DrawPlan::push_vertex(
  self : DrawPlan,
  x : Double,
  y : Double,
  u : Double,
  v : Double,
  r : Float,
  g : Float,
  b : Float,
  a : Float,
) -> Unit {
  let base = self.vertex_count * plan_vertex_floats
  let vertices = self.vertices
  vertices[base] = Float::from_double(x)
  vertices[base + 1] = Float::from_double(y)
  vertices[base + 2] = Float::from_double(u)
  vertices[base + 3] = Float::from_double(v)
  vertices[base + 4] = r
  vertices[base + 5] = g
  vertices[base + 6] = b
  vertices[base + 7] = a
  self.vertex_count = self.vertex_count + 1
}

///|
fn DrawPlan::push_index(self : DrawPlan, index : Int32) -> Unit {
  self.indices[self.index_count] = index
  self.index_count = self.index_count + 1
}

///|
/// Read one field of a recorded batch, or `None` past the end.
fn DrawPlan::batch_field(
  self : DrawPlan,
  index : Int32,
  field : Int32,
) -> Int32? {
  if index < 0 || index >= self.batch_count {
    None
  } else {
    Some(self.batches[index * plan_batch_ints + field])
  }
}

///|
/// Pack a blend equation into the key the native pipeline cache uses. The
/// arguments are `@gfx.BlendFactor::to_int` / `@gfx.BlendOperation::to_int`.
pub fn build_blend_key(
  src_factor_rgb : Int32,
  dst_factor_rgb : Int32,
  op_rgb : Int32,
  src_factor_alpha : Int32,
  dst_factor_alpha : Int32,
  op_alpha : Int32,
) -> Int32 {
  src_factor_rgb |
  (dst_factor_rgb << 4) |
  (op_rgb << 8) |
  (src_factor_alpha << 12) |
  (dst_factor_alpha << 16) |
  (op_alpha << 20)
}

///|
let planned_draw_plan : DrawPlan = DrawPlan::new()

///|
/// Attach indexed 2D geometry (`x, y, u, v` per vertex, NDC positions) to the
/// command recorded last. Triangles that reference a missing vertex are
/// skipped, as in the CPU rasterizer. Returns the number of triangles kept.
pub fn runtime_record_draw_geometry(
  vertex_data : Array[Double],
  indices : Array[Int32],
  uniform_r : Double,
  uniform_g : Double,
  uniform_b : Double,
  uniform_a : Double,
  texture_seed : Int32,
  blend_key : Int32,
) -> Int32 {
  let plan = planned_draw_plan
  if plan.batch_count == 0 {
    return 0
  }
  let vertex_count = vertex_data.length() / 4
  let triangle_count = indices.length() / 3
  plan.reserve_geometry(vertex_count, triangle_count * 3)
  let base_vertex = plan.vertex_count
  let first_index = plan.index_count
  let r = Float::from_double(uniform_r)
  let g = Float::from_double(uniform_g)
  let b = Float::from_double(uniform_b)
  let a = Float::from_double(uniform_a)
  for i in 0..<vertex_count {
    let base = i * 4
    plan.push_vertex(
      vertex_data[base],
      vertex_data[base + 1],
      vertex_data[base + 2],
      vertex_data[base + 3],
      r,
      g,
      b,
      a,
    )
  }
  let mut last_triangle = -1
  for t in 0..<triangle_count {
    let i0 = indices[t * 3]
    let i1 = indices[t * 3 + 1]
    let i2 = indices[t * 3 + 2]
    if i0 < 0 ||
      i1 < 0 ||
      i2 < 0 ||
      i0 >= vertex_count ||
      i1 >= vertex_count ||
      i2 >= vertex_count {
      continue
    }
    plan.push_index(base_vertex + i0)
    plan.push_index(base_vertex + i1)
    plan.push_index(base_vertex + i2)
    last_triangle = t
  }
  let safe_texture_seed = if texture_seed < 0 { 0 } else { texture_seed }
  plan.set_last_batch_geometry(first_index, safe_texture_seed, blend_key)
  if last_triangle >= 0 {
    let a0 = indices[last_triangle * 3] * 4
    let b0 = indices[last_triangle * 3 + 1] * 4
    let c0 = indices[last_triangle * 3 + 2] * 4
    set_last_triangle_payload(
      vertex_data[a0],
      vertex_data[a0 + 1],
      vertex_data[b0],
      vertex_data[b0 + 1],
      vertex_data[c0],
      vertex_data[c0 + 1],
      vertex_data[a0 + 2],
      vertex_data[a0 + 3],
      vertex_data[b0 + 2],
      vertex_data[b0 + 3],
      vertex_data[c0 + 2],
      vertex_data[c0 + 3],
      uniform_r,
      uniform_g,
      uniform_b,
      uniform_a,
      safe_texture_seed,
    )
  }
  (plan.index_count - first_index) / 3
}

///|
/// A payload too short for three `x, y, u, v` vertices is positions only.
/// `@renderer2d.decode_triangle_payload` gives the corners of each triangle
/// fixed UVs, so shared vertices are split. Triangles that reference a missing
/// vertex are dropped.
pub fn expand_positions(
  positions : Array[Double],
  indices : Array[Int32],
) -> (Array[Double], Array[Int32]) {
  let vertex_count = positions.length() / 2
  let vertices : Array[Double] = []
  let expanded : Array[Int32] = []
  for t in 0..<(indices.length() / 3) {
    let corners = [indices[t * 3], indices[t * 3 + 1], indices[t * 3 + 2]]
    if corners.iter().any(i => i < 0 || i >= vertex_count) {
      continue
    }
    for corner, index in corners {
      expanded.push(expanded.length())
      vertices.push(positions[index * 2])
      vertices.push(positions[index * 2 + 1])
      vertices.push(if corner == 0 { 0.0 } else { 1.0 })
      vertices.push(if corner == 2 { 1.0 } else { 0.0 })
    }
  }
  (vertices, expanded)
}
