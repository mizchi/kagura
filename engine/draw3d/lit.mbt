///|
fn lit_uniform_struct_wgsl() -> String {
  "struct Uniforms {\n" +
  "  mvp: mat4x4<f32>,\n" +
  "  model: mat4x4<f32>,\n" +
  "  normal_col0: vec4<f32>,\n" +
  "  normal_col1: vec4<f32>,\n" +
  "  normal_col2: vec4<f32>,\n" +
  "  light_dir: vec4<f32>,\n" +
  "  light_color: vec4<f32>,\n" +
  "  ambient_color: vec4<f32>,\n" +
  "};\n\n"
}

///|
fn lit_normal_mat_wgsl() -> String {
  "  let normal_mat = mat3x3<f32>(\n" +
  "    uniforms.normal_col0.xyz,\n" +
  "    uniforms.normal_col1.xyz,\n" +
  "    uniforms.normal_col2.xyz,\n" +
  "  );\n"
}

///|
fn lit_fragment_lighting_wgsl() -> String {
  "  let normal = normalize(in.world_normal);\n" +
  "  let light_dir = normalize(-uniforms.light_dir.xyz);\n" +
  "  let ndotl = max(dot(normal, light_dir), 0.0);\n" +
  "  let diffuse = uniforms.light_color.xyz * ndotl;\n" +
  "  let ambient = uniforms.ambient_color.xyz;\n"
}

///|
/// WGSL shader source for lit 3D rendering with texture sampling.
/// Vertex format: position(3) + normal(3) + uv(2) = stride 8.
/// Uniform struct: 56 dwords (MVP + Model + NormalMatrix + Lighting).
pub fn shader3d_lit_wgsl() -> String {
  lit_uniform_struct_wgsl() +
  "@group(0) @binding(0) var<uniform> uniforms: Uniforms;\n" +
  "@group(0) @binding(1) var tex: texture_2d<f32>;\n" +
  "@group(0) @binding(2) var tex_sampler: sampler;\n\n" +
  "struct VertexInput {\n" +
  "  @location(0) position: vec3<f32>,\n" +
  "  @location(1) normal: vec3<f32>,\n" +
  "  @location(2) uv: vec2<f32>,\n" +
  "};\n\n" +
  "struct VertexOutput {\n" +
  "  @builtin(position) clip_position: vec4<f32>,\n" +
  "  @location(0) world_normal: vec3<f32>,\n" +
  "  @location(1) uv: vec2<f32>,\n" +
  "};\n\n" +
  "@vertex fn vs_main(input: VertexInput) -> VertexOutput {\n" +
  "  var out: VertexOutput;\n" +
  "  out.clip_position = uniforms.mvp * vec4<f32>(input.position, 1.0);\n" +
  lit_normal_mat_wgsl() +
  "  out.world_normal = normalize(normal_mat * input.normal);\n" +
  "  out.uv = input.uv;\n" +
  "  return out;\n" +
  "}\n\n" +
  "@fragment fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {\n" +
  lit_fragment_lighting_wgsl() +
  "  let tex_color = textureSample(tex, tex_sampler, in.uv);\n" +
  "  let lit_color = tex_color.rgb * (diffuse + ambient);\n" +
  "  return vec4<f32>(lit_color, tex_color.a);\n" +
  "}\n"
}

///|
/// WGSL shader source for lit 3D rendering without texture (white base color).
/// Vertex format: position(3) + normal(3) + uv(2) = stride 8.
/// Uniform struct: 56 dwords (MVP + Model + NormalMatrix + Lighting).
pub fn shader3d_lit_untextured_wgsl() -> String {
  lit_uniform_struct_wgsl() +
  "@group(0) @binding(0) var<uniform> uniforms: Uniforms;\n\n" +
  "struct VertexInput {\n" +
  "  @location(0) position: vec3<f32>,\n" +
  "  @location(1) normal: vec3<f32>,\n" +
  "  @location(2) uv: vec2<f32>,\n" +
  "};\n\n" +
  "struct VertexOutput {\n" +
  "  @builtin(position) clip_position: vec4<f32>,\n" +
  "  @location(0) world_normal: vec3<f32>,\n" +
  "};\n\n" +
  "@vertex fn vs_main(input: VertexInput) -> VertexOutput {\n" +
  "  var out: VertexOutput;\n" +
  "  out.clip_position = uniforms.mvp * vec4<f32>(input.position, 1.0);\n" +
  lit_normal_mat_wgsl() +
  "  out.world_normal = normalize(normal_mat * input.normal);\n" +
  "  return out;\n" +
  "}\n\n" +
  "@fragment fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {\n" +
  lit_fragment_lighting_wgsl() +
  "  let lit_color = diffuse + ambient;\n" +
  "  return vec4<f32>(lit_color, 1.0);\n" +
  "}\n"
}

///|
/// WGSL shader source for lit 3D rendering with uniform base color.
/// Vertex format: position(3) + normal(3) + uv(2) = stride 8.
/// Uniform struct: 60 dwords (MVP + Model + NormalMatrix + Lighting + BaseColor).
pub fn shader3d_lit_colored_wgsl() -> String {
  "struct ColoredUniforms {\n" +
  "  mvp: mat4x4<f32>,\n" +
  "  model: mat4x4<f32>,\n" +
  "  normal0: vec4<f32>,\n" +
  "  normal1: vec4<f32>,\n" +
  "  normal2: vec4<f32>,\n" +
  "  light_dir: vec4<f32>,\n" +
  "  light_color: vec4<f32>,\n" +
  "  ambient_color: vec4<f32>,\n" +
  "  base_color: vec4<f32>,\n" +
  "};\n\n" +
  "@group(0) @binding(0) var<uniform> uniforms: ColoredUniforms;\n\n" +
  "struct VertexInput {\n" +
  "  @location(0) position: vec3<f32>,\n" +
  "  @location(1) normal: vec3<f32>,\n" +
  "  @location(2) uv: vec2<f32>,\n" +
  "};\n\n" +
  "struct VertexOutput {\n" +
  "  @builtin(position) clip_position: vec4<f32>,\n" +
  "  @location(0) world_normal: vec3<f32>,\n" +
  "};\n\n" +
  "@vertex fn vs_main(input: VertexInput) -> VertexOutput {\n" +
  "  var out: VertexOutput;\n" +
  "  out.clip_position = uniforms.mvp * vec4<f32>(input.position, 1.0);\n" +
  "  let normal_mat = mat3x3<f32>(uniforms.normal0.xyz, uniforms.normal1.xyz, uniforms.normal2.xyz);\n" +
  "  out.world_normal = normalize(normal_mat * input.normal);\n" +
  "  return out;\n" +
  "}\n\n" +
  "@fragment fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {\n" +
  "  let normal = normalize(in.world_normal);\n" +
  "  let light_dir = normalize(-uniforms.light_dir.xyz);\n" +
  "  let ndotl = max(dot(normal, light_dir), 0.0);\n" +
  "  let diffuse = uniforms.light_color.xyz * ndotl;\n" +
  "  let ambient = uniforms.ambient_color.xyz;\n" +
  "  let lit_color = uniforms.base_color.rgb * (diffuse + ambient);\n" +
  "  return vec4<f32>(lit_color, uniforms.base_color.a);\n" +
  "}\n"
}

///|
fn lit_uniform_dwords_with_light_dwords(
  model : @math3d.Mat4,
  view_projection : @math3d.Mat4,
  light_dwords : Array[Int32],
  dword_count~ : Int32 = 56,
  storage~ : Array[Int32]? = None,
) -> Array[Int32] {
  let mvp = view_projection.multiply(model)
  let dwords = match storage {
    Some(values) => {
      guard values.length() == dword_count else {
        abort("Invalid uniform storage length")
      }
      for i in 0..<dword_count {
        values[i] = 0
      }
      values
    }
    None => Array::make(dword_count, 0)
  }
  for i in 0..<16 {
    dwords[i] = f32(mvp.elements[i])
    dwords[16 + i] = f32(model.elements[i])
  }
  let normal_dw = @light3d.normal_matrix_uniform_dwords(model)
  for i in 0..<12 {
    dwords[32 + i] = normal_dw[i]
    dwords[44 + i] = light_dwords[i]
  }
  dwords
}

///|
/// Encode lit uniform data as 56 dwords:
/// MVP(16) + Model(16) + NormalMatrix(12) + Light(12).
pub fn lit_uniform_dwords(
  model : @math3d.Mat4,
  view_projection : @math3d.Mat4,
  lighting : @light3d.LightingEnvironment,
) -> Array[Int32] {
  let light_dw = @light3d.light_uniform_dwords(lighting)
  lit_uniform_dwords_with_light_dwords(model, view_projection, light_dw)
}

///|
/// Encode lit uniform data with uniform base color as 60 dwords.
/// MVP(16) + Model(16) + NormalMatrix(12) + Light(12) + BaseColor(4).
pub fn lit_colored_uniform_dwords(
  model : @math3d.Mat4,
  view_projection : @math3d.Mat4,
  lighting : @light3d.LightingEnvironment,
  base_color : @math3d.Vec4,
) -> Array[Int32] {
  let dwords = lit_uniform_dwords(model, view_projection, lighting)
  dwords.push(f32(base_color.x))
  dwords.push(f32(base_color.y))
  dwords.push(f32(base_color.z))
  dwords.push(f32(base_color.w))
  dwords
}

///|
/// Build a lit DrawTrianglesCommand from a 3D mesh with lighting.
pub fn new_lit_mesh_draw_command(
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
  src_image_ids : Array[Int32],
) -> @gfx.DrawTrianglesCommand {
  let light_dwords = @light3d.light_uniform_dwords(lighting)
  new_lit_mesh_draw_command_with_light_dwords(
    dst, shader, dst_region, index_offset, pipeline_id, uniform_hash, blend, mesh,
    model_matrix, view_projection, light_dwords, src_image_ids,
  )
}

///|
/// Build a lit DrawTrianglesCommand from a 3D mesh with prepacked light dwords.
pub fn new_lit_mesh_draw_command_with_light_dwords(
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
  light_dwords : Array[Int32],
  src_image_ids : Array[Int32],
) -> @gfx.DrawTrianglesCommand {
  let uniform_dwords = lit_uniform_dwords_with_light_dwords(
    model_matrix, view_projection, light_dwords,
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

///|
/// Build a lit DrawTrianglesCommand from a 3D mesh with lighting and uniform base color.
pub fn new_lit_colored_mesh_draw_command(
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
  base_color : @math3d.Vec4,
  src_image_ids : Array[Int32],
) -> @gfx.DrawTrianglesCommand {
  let uniform_dwords = lit_colored_uniform_dwords(
    model_matrix, view_projection, lighting, base_color,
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
