///|
/// WGSL shader source for particle rendering.
/// Vertex format: position(3) + normal(3) + uv(2) = stride 8.
/// Normal channels (nx,ny,nz) encode RGB color, uv.x encodes alpha.
/// Uniform: MVP only (16 dwords).
pub fn shader3d_particle_wgsl() -> String {
  "struct Uniforms {\n" +
  "  mvp: mat4x4<f32>,\n" +
  "};\n\n" +
  "@group(0) @binding(0) var<uniform> uniforms: Uniforms;\n\n" +
  "struct VertexInput {\n" +
  "  @location(0) position: vec3<f32>,\n" +
  "  @location(1) normal: vec3<f32>,\n" +
  "  @location(2) uv: vec2<f32>,\n" +
  "};\n\n" +
  "struct VertexOutput {\n" +
  "  @builtin(position) clip_position: vec4<f32>,\n" +
  "  @location(0) color: vec3<f32>,\n" +
  "  @location(1) alpha: f32,\n" +
  "};\n\n" +
  "@vertex fn vs_main(input: VertexInput) -> VertexOutput {\n" +
  "  var out: VertexOutput;\n" +
  "  out.clip_position = uniforms.mvp * vec4<f32>(input.position, 1.0);\n" +
  "  out.color = input.normal;\n" +
  "  out.alpha = input.uv.x;\n" +
  "  return out;\n" +
  "}\n\n" +
  "@fragment fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {\n" +
  "  return vec4<f32>(in.color, in.alpha);\n" +
  "}\n"
}

///|
/// Encode particle uniform data as 16 dwords (MVP only).
pub fn particle_uniform_dwords(vp : @math3d.Mat4) -> Array[Int32] {
  mat4_to_uniform_dwords(vp)
}

///|
/// Build a particle DrawTrianglesCommand.
pub fn new_particle_draw_command(
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  dst_region : @gfx.DstRegion,
  index_offset : Int32,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  vertex_data : Array[Double],
  indices : Array[Int32],
  view_projection : @math3d.Mat4,
  src_image_ids : Array[Int32],
) -> @gfx.DrawTrianglesCommand {
  let uniform_dwords = particle_uniform_dwords(view_projection)
  @gfx.new_draw_triangles_command(
    dst,
    shader,
    [dst_region],
    index_offset,
    pipeline_id,
    uniform_hash,
    blend,
    vertex_data,
    indices,
    src_image_ids,
    uniform_dwords,
    vertex_stride_hint=@mesh3d.vertex3d_stride,
  )
}

///|
/// Build a PBR DrawTrianglesCommand.
pub fn new_pbr_mesh_draw_command(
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
  lighting : @light3d.LightingEnvironment,
  metallic : Double,
  roughness : Double,
  base_color : @math3d.Vec4,
  emissive : @math3d.Vec3,
  camera_pos : @math3d.Vec3,
  src_image_ids : Array[Int32],
  environment~ : PbrEnvironment? = None,
  shadow~ : PbrShadow? = None,
  viewport_height~ : Double = 0.0,
  receive_shadow~ : Bool = true,
  storage~ : Array[Int32]? = None,
) -> @gfx.DrawTrianglesCommand {
  let uniform_dwords = pbr_uniform_dwords(
    model_matrix,
    view_projection,
    lighting,
    metallic,
    roughness,
    base_color,
    emissive,
    camera_pos,
    environment~,
    shadow~,
    viewport_height~,
    receive_shadow~,
    storage~,
  )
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
