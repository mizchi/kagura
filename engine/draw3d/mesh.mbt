///|
/// 3D draw command builders.
///
/// Generates DrawTrianglesCommand from 3D mesh data and MVP matrices.
/// Includes lit shaders and lighting-aware draw commands.

// Encode a Double as the IEEE 754 f32 bit pattern (round to nearest-even).
// Uses the hardware-mapped intrinsic chain (f64 -> f32 -> reinterpret as int)
// instead of gfx.double_to_f32_bits, whose manual bit twiddling goes through
// int64 ops and is the dominant cost of uniform construction on the JS
// target. Bit patterns differ from gfx's by at most 1 ULP (gfx truncates
// the mantissa, this rounds correctly); shader-side math is unaffected.
fn f32(v : Double) -> Int32 {
  Float::from_double(v).reinterpret_as_int()
}

///|
/// Encode a Mat4 as 16 f32 dwords for uniform buffer.
pub fn mat4_to_uniform_dwords(m : @math3d.Mat4) -> Array[Int32] {
  let dwords : Array[Int32] = Array::make(16, 0)
  for i in 0..<16 {
    dwords[i] = f32(m.elements[i])
  }
  dwords
}

///|
// Write into caller-owned, zero-initialized uniform storage. Keeping the final
// size avoids repeated Array growth and explicit per-bone padding in hot paths.
fn write_mat4_uniform_dwords(
  dwords : Array[Int32],
  offset : Int32,
  matrix : @math3d.Mat4,
) -> Unit {
  for i in 0..<16 {
    dwords[offset + i] = f32(matrix.elements[i])
  }
}

///|
/// Compute MVP matrix and encode as uniform dwords.
pub fn mvp_uniform_dwords(
  model : @math3d.Mat4,
  view_projection : @math3d.Mat4,
) -> Array[Int32] {
  let mvp = view_projection.multiply(model)
  mat4_to_uniform_dwords(mvp)
}

///|
/// Build a DrawTrianglesCommand from a 3D mesh and transformation matrices.
pub fn new_mesh_draw_command(
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  dst_region : @gfx.DstRegion,
  index_offset : Int32,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  mesh : @mesh3d.Mesh3D,
  model_matrix : @math3d.Mat4,
  view_projection : @math3d.Mat4,
  src_image_ids : Array[Int32],
) -> @gfx.DrawTrianglesCommand {
  let uniform_dwords = mvp_uniform_dwords(model_matrix, view_projection)
  @gfx.new_draw_triangles_command(
    dst,
    shader,
    [dst_region],
    index_offset,
    pipeline_id,
    uniform_hash,
    blend,
    mesh.vertex_data,
    mesh.indices,
    src_image_ids,
    uniform_dwords,
    vertex_stride_hint=mesh.format.stride(),
  )
}
