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
let max_particle_instances : Int32 = 1024

///|
/// mvp(16) + camera right(4) + camera up(4).
let particle_instances_offset : Int32 = 24

///|
/// Particles one command of `new_particle_instanced_draw_command` can hold.
pub fn particle_max_instances() -> Int32 {
  max_particle_instances
}

///|
/// WGSL shader that expands a unit quad into one billboard per instance.
/// Colors and blending match `shader3d_particle_wgsl`.
pub fn shader3d_particle_instanced_wgsl() -> String {
  "struct Particle {\n" +
  "  center_half: vec4<f32>,\n" +
  "  color: vec4<f32>,\n" +
  "};\n\n" +
  "struct Uniforms {\n" +
  "  mvp: mat4x4<f32>,\n" +
  "  camera_right: vec4<f32>,\n" +
  "  camera_up: vec4<f32>,\n" +
  "  particles: array<Particle, 1024>,\n" +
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
  "@vertex fn vs_main(input: VertexInput, @builtin(instance_index) iid: u32) -> VertexOutput {\n" +
  "  let center = uniforms.particles[iid].center_half;\n" +
  "  let color = uniforms.particles[iid].color;\n" +
  "  let world = center.xyz + center.w * (input.position.x * uniforms.camera_right.xyz + input.position.y * uniforms.camera_up.xyz);\n" +
  "  var out: VertexOutput;\n" +
  "  out.clip_position = uniforms.mvp * vec4<f32>(world, 1.0);\n" +
  "  out.color = color.rgb;\n" +
  "  out.alpha = color.a;\n" +
  "  return out;\n" +
  "}\n\n" +
  "@fragment fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {\n" +
  "  return vec4<f32>(in.color, in.alpha);\n" +
  "}\n"
}

///|
/// Storage for one command's uniforms. Reuse it once the previous frame has
/// been submitted; `write_particle_view` and `write_particle_instance` fill it.
pub fn new_particle_instance_dwords() -> Array[Int32] {
  Array::make(particle_instances_offset + max_particle_instances * 8, 0)
}

///|
pub fn write_particle_view(
  dwords : Array[Int32],
  view_projection : @math3d.Mat4,
  camera_right : @math3d.Vec3,
  camera_up : @math3d.Vec3,
) -> Unit {
  write_mat4_uniform_dwords(dwords, 0, view_projection)
  dwords[16] = f32(camera_right.x)
  dwords[17] = f32(camera_right.y)
  dwords[18] = f32(camera_right.z)
  dwords[20] = f32(camera_up.x)
  dwords[21] = f32(camera_up.y)
  dwords[22] = f32(camera_up.z)
}

///|
pub fn write_particle_instance(
  dwords : Array[Int32],
  index : Int32,
  center : @math3d.Vec3,
  half_size : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  let at = particle_instances_offset + index * 8
  dwords[at] = f32(center.x)
  dwords[at + 1] = f32(center.y)
  dwords[at + 2] = f32(center.z)
  dwords[at + 3] = f32(half_size)
  dwords[at + 4] = f32(r)
  dwords[at + 5] = f32(g)
  dwords[at + 6] = f32(b)
  dwords[at + 7] = f32(a)
}

///|
/// The quad every billboard instance is expanded from.
let particle_quad_vertices : Array[Double] = [
  -1.0, -1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, -1.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0,
  1.0, 1.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, -1.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0,
]

///|
let particle_quad_indices : Array[Int32] = [0, 1, 2, 0, 2, 3]

///|
/// Draw the first `count` particles written to `dwords`, in that order.
pub fn new_particle_instanced_draw_command(
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  screen_w : Int32,
  screen_h : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  dwords : Array[Int32],
  count : Int32,
) -> @gfx.DrawTrianglesCommand {
  @gfx.new_draw_triangles_command(
    dst,
    shader,
    [
      @gfx.new_dst_region(
        0,
        0,
        screen_w,
        screen_h,
        particle_quad_indices.length(),
      ),
    ],
    0,
    shader.id,
    uniform_hash,
    blend,
    particle_quad_vertices,
    particle_quad_indices,
    [],
    dwords,
    instance_count=count,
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
