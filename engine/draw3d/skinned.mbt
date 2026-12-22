///|
let max_bones : Int32 = 64

///|
let max_skinned_instances : Int32 = 64

///|
pub fn skinned_instanced_max_instances() -> Int32 {
  max_skinned_instances
}

///|
/// Uniform struct for skinned lit shader.
/// Layout: MVP(16) + Model(16) + NormalMatrix(12) + Light(12) + num_bones(4, padded) + bone_matrices(MAX_BONES*16).
fn skinned_lit_uniform_struct_wgsl() -> String {
  "const MAX_BONES: u32 = 64u;\n\n" +
  "struct Uniforms {\n" +
  "  mvp: mat4x4<f32>,\n" +
  "  model: mat4x4<f32>,\n" +
  "  normal_col0: vec4<f32>,\n" +
  "  normal_col1: vec4<f32>,\n" +
  "  normal_col2: vec4<f32>,\n" +
  "  light_dir: vec4<f32>,\n" +
  "  light_color: vec4<f32>,\n" +
  "  ambient_color: vec4<f32>,\n" +
  "  num_bones: vec4<f32>,\n" +
  "  bone_matrices: array<mat4x4<f32>, 64>,\n" +
  "};\n\n"
}

///|
/// WGSL shader source for lit 3D rendering with GPU skinning.
/// Vertex format: position(3) + normal(3) + uv(2) + joints(4) + weights(4) = stride 16.
pub fn shader3d_lit_skinned_wgsl() -> String {
  skinned_lit_uniform_struct_wgsl() +
  "@group(0) @binding(0) var<uniform> uniforms: Uniforms;\n" +
  "@group(0) @binding(1) var tex: texture_2d<f32>;\n" +
  "@group(0) @binding(2) var tex_sampler: sampler;\n\n" +
  "struct VertexInput {\n" +
  "  @location(0) position: vec3<f32>,\n" +
  "  @location(1) normal: vec3<f32>,\n" +
  "  @location(2) uv: vec2<f32>,\n" +
  "  @location(3) joints: vec4<f32>,\n" +
  "  @location(4) weights: vec4<f32>,\n" +
  "};\n\n" +
  "struct VertexOutput {\n" +
  "  @builtin(position) clip_position: vec4<f32>,\n" +
  "  @location(0) world_normal: vec3<f32>,\n" +
  "  @location(1) uv: vec2<f32>,\n" +
  "};\n\n" +
  "@vertex fn vs_main(input: VertexInput) -> VertexOutput {\n" +
  "  let pre_skinned = uniforms.num_bones.y > 0.5;\n" +
  "  var skinned_pos = vec4<f32>(input.position, 1.0);\n" +
  "  var skinned_normal = input.normal;\n" +
  "  if (!pre_skinned) {\n" +
  "    var skin_mat = mat4x4<f32>();\n" +
  "    for (var i = 0u; i < 4u; i = i + 1u) {\n" +
  "      let joint_idx = u32(input.joints[i]);\n" +
  "      let weight = input.weights[i];\n" +
  "      if (weight > 0.0) {\n" +
  "        skin_mat = skin_mat + weight * uniforms.bone_matrices[joint_idx];\n" +
  "      }\n" +
  "    }\n" +
  "    skinned_pos = skin_mat * vec4<f32>(input.position, 1.0);\n" +
  "    skinned_normal = (skin_mat * vec4<f32>(input.normal, 0.0)).xyz;\n" +
  "  }\n" +
  "  var out: VertexOutput;\n" +
  "  out.clip_position = uniforms.mvp * skinned_pos;\n" +
  lit_normal_mat_wgsl() +
  "  out.world_normal = normalize(normal_mat * skinned_normal);\n" +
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
fn skinned_instanced_lit_uniform_struct_wgsl() -> String {
  "const MAX_BONES: u32 = 64u;\n" +
  "const MAX_INSTANCES: u32 = 64u;\n\n" +
  "struct InstanceData {\n" +
  "  model: mat4x4<f32>,\n" +
  "  color: vec4<f32>,\n" +
  "};\n\n" +
  "struct Uniforms {\n" +
  "  vp: mat4x4<f32>,\n" +
  "  light_dir: vec4<f32>,\n" +
  "  light_color: vec4<f32>,\n" +
  "  ambient_color: vec4<f32>,\n" +
  "  num_bones: vec4<f32>,\n" +
  "  bone_matrices: array<mat4x4<f32>, 64>,\n" +
  "  instance_count: vec4<f32>,\n" +
  "  instances: array<InstanceData, 64>,\n" +
  "};\n\n"
}

///|
pub fn shader3d_lit_skinned_instanced_wgsl() -> String {
  skinned_instanced_lit_uniform_struct_wgsl() +
  "@group(0) @binding(0) var<uniform> uniforms: Uniforms;\n" +
  "@group(0) @binding(1) var tex: texture_2d<f32>;\n" +
  "@group(0) @binding(2) var tex_sampler: sampler;\n\n" +
  "struct VertexInput {\n" +
  "  @location(0) position: vec3<f32>,\n" +
  "  @location(1) normal: vec3<f32>,\n" +
  "  @location(2) uv: vec2<f32>,\n" +
  "  @location(3) joints: vec4<f32>,\n" +
  "  @location(4) weights: vec4<f32>,\n" +
  "};\n\n" +
  "struct VertexOutput {\n" +
  "  @builtin(position) clip_position: vec4<f32>,\n" +
  "  @location(0) world_normal: vec3<f32>,\n" +
  "  @location(1) uv: vec2<f32>,\n" +
  "  @location(2) inst_color: vec4<f32>,\n" +
  "};\n\n" +
  "@vertex fn vs_main(input: VertexInput, @builtin(instance_index) iid: u32) -> VertexOutput {\n" +
  "  let inst = uniforms.instances[iid];\n" +
  "  var skin_mat = mat4x4<f32>();\n" +
  "  for (var i = 0u; i < 4u; i = i + 1u) {\n" +
  "    let joint_idx = u32(input.joints[i]);\n" +
  "    let weight = input.weights[i];\n" +
  "    if (weight > 0.0) {\n" +
  "      skin_mat = skin_mat + weight * uniforms.bone_matrices[joint_idx];\n" +
  "    }\n" +
  "  }\n" +
  "  let skinned_pos = skin_mat * vec4<f32>(input.position, 1.0);\n" +
  "  let skinned_normal = (skin_mat * vec4<f32>(input.normal, 0.0)).xyz;\n" +
  "  let world_pos = inst.model * skinned_pos;\n" +
  "  var out: VertexOutput;\n" +
  "  out.clip_position = uniforms.vp * world_pos;\n" +
  "  let normal_mat = mat3x3<f32>(inst.model[0].xyz, inst.model[1].xyz, inst.model[2].xyz);\n" +
  "  out.world_normal = normalize(normal_mat * skinned_normal);\n" +
  "  out.uv = input.uv;\n" +
  "  out.inst_color = inst.color;\n" +
  "  return out;\n" +
  "}\n\n" +
  "@fragment fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {\n" +
  lit_fragment_lighting_wgsl() +
  "  let tex_color = textureSample(tex, tex_sampler, in.uv);\n" +
  "  let lit_color = tex_color.rgb * in.inst_color.rgb * (diffuse + ambient);\n" +
  "  return vec4<f32>(lit_color, tex_color.a * in.inst_color.a);\n" +
  "}\n"
}

///|
fn skinned_instanced_monochrome_lit_uniform_struct_wgsl() -> String {
  "const MAX_BONES: u32 = 64u;\n" +
  "const MAX_INSTANCES: u32 = 64u;\n\n" +
  "struct Uniforms {\n" +
  "  vp: mat4x4<f32>,\n" +
  "  light_dir: vec4<f32>,\n" +
  "  light_color: vec4<f32>,\n" +
  "  ambient_color: vec4<f32>,\n" +
  "  num_bones: vec4<f32>,\n" +
  "  bone_matrices: array<mat4x4<f32>, 64>,\n" +
  "  instance_count: vec4<f32>,\n" +
  "  base_color: vec4<f32>,\n" +
  "  instance_models: array<mat4x4<f32>, 64>,\n" +
  "};\n\n"
}

///|
pub fn shader3d_lit_skinned_instanced_monochrome_wgsl() -> String {
  skinned_instanced_monochrome_lit_uniform_struct_wgsl() +
  "@group(0) @binding(0) var<uniform> uniforms: Uniforms;\n" +
  "@group(0) @binding(1) var tex: texture_2d<f32>;\n" +
  "@group(0) @binding(2) var tex_sampler: sampler;\n\n" +
  "struct VertexInput {\n" +
  "  @location(0) position: vec3<f32>,\n" +
  "  @location(1) normal: vec3<f32>,\n" +
  "  @location(2) uv: vec2<f32>,\n" +
  "  @location(3) joints: vec4<f32>,\n" +
  "  @location(4) weights: vec4<f32>,\n" +
  "};\n\n" +
  "struct VertexOutput {\n" +
  "  @builtin(position) clip_position: vec4<f32>,\n" +
  "  @location(0) world_normal: vec3<f32>,\n" +
  "  @location(1) uv: vec2<f32>,\n" +
  "};\n\n" +
  "@vertex fn vs_main(input: VertexInput, @builtin(instance_index) iid: u32) -> VertexOutput {\n" +
  "  let model = uniforms.instance_models[iid];\n" +
  "  var skin_mat = mat4x4<f32>();\n" +
  "  for (var i = 0u; i < 4u; i = i + 1u) {\n" +
  "    let joint_idx = u32(input.joints[i]);\n" +
  "    let weight = input.weights[i];\n" +
  "    if (weight > 0.0) {\n" +
  "      skin_mat = skin_mat + weight * uniforms.bone_matrices[joint_idx];\n" +
  "    }\n" +
  "  }\n" +
  "  let skinned_pos = skin_mat * vec4<f32>(input.position, 1.0);\n" +
  "  let skinned_normal = (skin_mat * vec4<f32>(input.normal, 0.0)).xyz;\n" +
  "  let world_pos = model * skinned_pos;\n" +
  "  var out: VertexOutput;\n" +
  "  out.clip_position = uniforms.vp * world_pos;\n" +
  "  let normal_mat = mat3x3<f32>(model[0].xyz, model[1].xyz, model[2].xyz);\n" +
  "  out.world_normal = normalize(normal_mat * skinned_normal);\n" +
  "  out.uv = input.uv;\n" +
  "  return out;\n" +
  "}\n\n" +
  "@fragment fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {\n" +
  lit_fragment_lighting_wgsl() +
  "  let tex_color = textureSample(tex, tex_sampler, in.uv);\n" +
  "  let lit_color = tex_color.rgb * uniforms.base_color.rgb * (diffuse + ambient);\n" +
  "  return vec4<f32>(lit_color, tex_color.a * uniforms.base_color.a);\n" +
  "}\n"
}

///|
/// Compute uniform dwords count for skinned lit shader.
/// 56 (base lit) + 4 (num_bones padded) + MAX_BONES * 16 (bone matrices).
pub fn skinned_lit_uniform_dwords() -> Int32 {
  56 + 4 + max_bones * 16
}

///|
pub fn skinned_instanced_lit_uniform_dwords(
  view_projection : @math3d.Mat4,
  lighting : @light3d.LightingEnvironment,
  skinning_matrices : Array[@math3d.Mat4],
  instance_matrices : Array[@math3d.Mat4],
  instance_colors : Array[@math3d.Vec4],
) -> Array[Int32] {
  let dwords = mat4_to_uniform_dwords(view_projection)
  let light_dw = @light3d.light_uniform_dwords(lighting)
  for i in 0..<light_dw.length() {
    dwords.push(light_dw[i])
  }
  let bone_count = if skinning_matrices.length() < max_bones {
    skinning_matrices.length()
  } else {
    max_bones
  }
  dwords.push(f32(bone_count.to_double()))
  dwords.push(f32(0.0))
  dwords.push(f32(0.0))
  dwords.push(f32(0.0))
  for i in 0..<bone_count {
    for j in 0..<16 {
      dwords.push(f32(skinning_matrices[i].elements[j]))
    }
  }
  for _i in bone_count..<max_bones {
    for _j in 0..<16 {
      dwords.push(0)
    }
  }
  let count = if instance_matrices.length() < instance_colors.length() {
    instance_matrices.length()
  } else {
    instance_colors.length()
  }
  dwords.push(f32(count.to_double()))
  dwords.push(f32(0.0))
  dwords.push(f32(0.0))
  dwords.push(f32(0.0))
  let inst_count = if count < max_skinned_instances {
    count
  } else {
    max_skinned_instances
  }
  for i in 0..<inst_count {
    let m = instance_matrices[i]
    for j in 0..<16 {
      dwords.push(f32(m.elements[j]))
    }
    let c = instance_colors[i]
    dwords.push(f32(c.x))
    dwords.push(f32(c.y))
    dwords.push(f32(c.z))
    dwords.push(f32(c.w))
  }
  for _i in inst_count..<max_skinned_instances {
    for _j in 0..<20 {
      dwords.push(0)
    }
  }
  dwords
}

///|
pub fn skinned_instanced_monochrome_lit_uniform_dwords(
  view_projection : @math3d.Mat4,
  lighting : @light3d.LightingEnvironment,
  skinning_matrices : Array[@math3d.Mat4],
  instance_matrices : Array[@math3d.Mat4],
  base_color : @math3d.Vec4,
) -> Array[Int32] {
  // vp(16), light(12), bone count(4), palette(64x16), instance count(4),
  // color(4), models(64x16). Unused entries and vec4 padding stay zero.
  let palette_offset = 32
  let count_offset = palette_offset + max_bones * 16
  let models_offset = count_offset + 8
  let dwords = Array::make(models_offset + max_skinned_instances * 16, 0)
  write_mat4_uniform_dwords(dwords, 0, view_projection)
  let light_dw = @light3d.light_uniform_dwords(lighting)
  for i in 0..<12 {
    dwords[16 + i] = light_dw[i]
  }
  let bone_count = skinning_matrices.length().min(max_bones)
  dwords[28] = f32(bone_count.to_double())
  for i in 0..<bone_count {
    write_mat4_uniform_dwords(
      dwords,
      palette_offset + i * 16,
      skinning_matrices[i],
    )
  }
  let inst_count = instance_matrices.length().min(max_skinned_instances)
  dwords[count_offset] = f32(inst_count.to_double())
  dwords[count_offset + 4] = f32(base_color.x)
  dwords[count_offset + 5] = f32(base_color.y)
  dwords[count_offset + 6] = f32(base_color.z)
  dwords[count_offset + 7] = f32(base_color.w)
  for i in 0..<inst_count {
    write_mat4_uniform_dwords(
      dwords,
      models_offset + i * 16,
      instance_matrices[i],
    )
  }
  dwords
}

///|
/// Build a skinned lit DrawTrianglesCommand.
/// `skinning_matrices` are the final bone matrices to upload.
pub fn new_skinned_lit_mesh_draw_command(
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  dst_region : @gfx.DstRegion,
  index_offset : Int32,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  vertex_data : Array[Double],
  indices : Array[Int32],
  model_matrix : @math3d.Mat4,
  view_projection : @math3d.Mat4,
  lighting : @light3d.LightingEnvironment,
  skinning_matrices : Array[@math3d.Mat4],
  src_image_ids : Array[Int32],
) -> @gfx.DrawTrianglesCommand {
  let dwords = lit_uniform_dwords_with_light_dwords(
    model_matrix,
    view_projection,
    @light3d.light_uniform_dwords(lighting),
    dword_count=skinned_lit_uniform_dwords(),
  )
  // Preserve the existing count field; palette storage is capped at MAX_BONES.
  dwords[56] = f32(skinning_matrices.length().to_double())
  let bone_count = skinning_matrices.length().min(max_bones)
  for i in 0..<bone_count {
    write_mat4_uniform_dwords(dwords, 60 + i * 16, skinning_matrices[i])
  }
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
    dwords,
    vertex_stride_hint=@mesh3d.VertexFormat::skinned_3d().stride(),
  )
}

///|
pub fn new_skinned_instanced_lit_mesh_draw_command(
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  dst_region : @gfx.DstRegion,
  blend : @gfx.BlendMode,
  vertex_data : Array[Double],
  indices : Array[Int32],
  view_projection : @math3d.Mat4,
  lighting : @light3d.LightingEnvironment,
  skinning_matrices : Array[@math3d.Mat4],
  instance_matrices : Array[@math3d.Mat4],
  instance_colors : Array[@math3d.Vec4],
  src_image_ids~ : Array[Int32] = [],
) -> @gfx.DrawTrianglesCommand {
  let count = if instance_matrices.length() < instance_colors.length() {
    instance_matrices.length()
  } else {
    instance_colors.length()
  }
  let clamped_count = if count < max_skinned_instances {
    count
  } else {
    max_skinned_instances
  }
  let dwords = skinned_instanced_lit_uniform_dwords(
    view_projection, lighting, skinning_matrices, instance_matrices, instance_colors,
  )
  @gfx.new_draw_triangles_command(
    dst,
    shader,
    [dst_region],
    0,
    0,
    0,
    blend,
    vertex_data,
    indices,
    src_image_ids,
    dwords,
    instance_count=clamped_count,
    vertex_stride_hint=@mesh3d.VertexFormat::skinned_3d().stride(),
  )
}

///|
pub fn new_skinned_instanced_monochrome_lit_mesh_draw_command(
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  dst_region : @gfx.DstRegion,
  blend : @gfx.BlendMode,
  vertex_data : Array[Double],
  indices : Array[Int32],
  view_projection : @math3d.Mat4,
  lighting : @light3d.LightingEnvironment,
  skinning_matrices : Array[@math3d.Mat4],
  instance_matrices : Array[@math3d.Mat4],
  base_color : @math3d.Vec4,
  src_image_ids~ : Array[Int32] = [],
) -> @gfx.DrawTrianglesCommand {
  let count = if instance_matrices.length() < max_skinned_instances {
    instance_matrices.length()
  } else {
    max_skinned_instances
  }
  let dwords = skinned_instanced_monochrome_lit_uniform_dwords(
    view_projection, lighting, skinning_matrices, instance_matrices, base_color,
  )
  @gfx.new_draw_triangles_command(
    dst,
    shader,
    [dst_region],
    0,
    0,
    0,
    blend,
    vertex_data,
    indices,
    src_image_ids,
    dwords,
    instance_count=count,
    vertex_stride_hint=@mesh3d.VertexFormat::skinned_3d().stride(),
  )
}

///|
/// Build a skinned lit DrawTrianglesCommand from Mesh3D + SkinData.
/// This packs stride-8 mesh vertices into stride-16 GPU skinning vertices.
pub fn new_skinned_lit_mesh_draw_command_from_skin(
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  dst_region : @gfx.DstRegion,
  index_offset : Int32,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  mesh : @mesh3d.Mesh3D,
  skin : @skeleton3d.SkinData,
  model_matrix : @math3d.Mat4,
  view_projection : @math3d.Mat4,
  lighting : @light3d.LightingEnvironment,
  skinning_matrices : Array[@math3d.Mat4],
  src_image_ids : Array[Int32],
) -> @gfx.DrawTrianglesCommand {
  let packed_vertex_data = @skeleton3d.build_skinned_vertex_data(mesh, skin)
  new_skinned_lit_mesh_draw_command(
    dst,
    shader,
    dst_region,
    index_offset,
    pipeline_id,
    uniform_hash,
    blend,
    packed_vertex_data,
    mesh.indices,
    model_matrix,
    view_projection,
    lighting,
    skinning_matrices,
    src_image_ids,
  )
}
