///|
fn pbr_uniform_struct_wgsl(environment : Bool, shadow : Bool) -> String {
  "struct Uniforms {\n" +
  "  mvp: mat4x4<f32>,\n" +
  "  model: mat4x4<f32>,\n" +
  "  normal_col0: vec4<f32>,\n" +
  "  normal_col1: vec4<f32>,\n" +
  "  normal_col2: vec4<f32>,\n" +
  "  light_dir: vec4<f32>,\n" +
  "  light_color: vec4<f32>,\n" +
  "  ambient_color: vec4<f32>,\n" +
  "  base_color: vec4<f32>,\n" +
  "  pbr_params: vec4<f32>,\n" +
  "  emissive: vec4<f32>,\n" +
  "  camera_pos: vec4<f32>,\n" +
  (if environment {
    "  environment_ground: vec4<f32>,\n  environment_params: vec4<f32>,\n  fog_color: vec4<f32>,\n"
  } else {
    ""
  }) +
  (if shadow {
    "  light_vp: mat4x4<f32>,\n  shadow_params: vec4<f32>,\n"
  } else {
    ""
  }) +
  "};\n\n"
}

///|
fn pbr_brdf_functions_wgsl() -> String {
  "const PI: f32 = 3.14159265359;\n\n" +
  "fn distribution_ggx(n: vec3<f32>, h: vec3<f32>, roughness: f32) -> f32 {\n" +
  "  let a = roughness * roughness;\n" +
  "  let a2 = a * a;\n" +
  "  let ndoth = max(dot(n, h), 0.0);\n" +
  "  let ndoth2 = ndoth * ndoth;\n" +
  "  let denom = ndoth2 * (a2 - 1.0) + 1.0;\n" +
  "  return a2 / (PI * denom * denom);\n" +
  "}\n\n" +
  "fn geometry_schlick_ggx(ndotv: f32, roughness: f32) -> f32 {\n" +
  "  let r = roughness + 1.0;\n" +
  "  let k = (r * r) / 8.0;\n" +
  "  return ndotv / (ndotv * (1.0 - k) + k);\n" +
  "}\n\n" +
  "fn geometry_smith(n: vec3<f32>, v: vec3<f32>, l: vec3<f32>, roughness: f32) -> f32 {\n" +
  "  let ndotv = max(dot(n, v), 0.0);\n" +
  "  let ndotl = max(dot(n, l), 0.0);\n" +
  "  return geometry_schlick_ggx(ndotv, roughness) * geometry_schlick_ggx(ndotl, roughness);\n" +
  "}\n\n" +
  "fn fresnel_schlick(cos_theta: f32, f0: vec3<f32>) -> vec3<f32> {\n" +
  "  return f0 + (1.0 - f0) * pow(clamp(1.0 - cos_theta, 0.0, 1.0), 5.0);\n" +
  "}\n\n"
}

///|
fn pbr_fragment_body_wgsl(
  unlit : Bool,
  environment : Bool,
  shadow : Bool,
) -> String {
  if unlit {
    return "  let color = albedo;\n"
  }
  "  let normal = normalize(in.world_normal);\n" +
  "  let view_dir = normalize(uniforms.camera_pos.xyz - in.world_position);\n" +
  "  let light_dir = normalize(-uniforms.light_dir.xyz);\n" +
  "  let half_dir = normalize(view_dir + light_dir);\n" +
  "  let metallic = uniforms.pbr_params.x;\n" +
  "  let roughness = uniforms.pbr_params.y;\n" +
  "  let ndotl = max(dot(normal, light_dir), 0.0);\n" +
  "  let f0 = mix(vec3<f32>(0.04), albedo, metallic);\n" +
  "  let ndf = distribution_ggx(normal, half_dir, roughness);\n" +
  "  let g = geometry_smith(normal, view_dir, light_dir, roughness);\n" +
  "  let f = fresnel_schlick(max(dot(half_dir, view_dir), 0.0), f0);\n" +
  "  let numerator = ndf * g * f;\n" +
  "  let denominator = 4.0 * max(dot(normal, view_dir), 0.0) * ndotl + 0.0001;\n" +
  "  let specular = numerator / denominator;\n" +
  "  let kd = (vec3<f32>(1.0) - f) * (1.0 - metallic);\n" +
  "  let radiance = uniforms.light_color.xyz;\n" +
  (if shadow {
    "  let shadow_factor = calc_shadow(in.world_position + normal * 0.04);\n" +
    "  let lo = (kd * albedo / PI + specular) * radiance * ndotl * shadow_factor;\n"
  } else {
    "  let lo = (kd * albedo / PI + specular) * radiance * ndotl;\n"
  }) +
  (if environment {
    environment_fragment_wgsl()
  } else {
    "  let ambient = uniforms.ambient_color.xyz * albedo;\n" +
    "  let emissive = uniforms.emissive.xyz;\n" +
    "  let color = lo + ambient + emissive;\n"
  })
}

///|
/// WGSL PBR shader with texture sampling (Cook-Torrance BRDF).
/// Uniform colors are linear. Enable texture_srgb for sRGB bytes uploaded into
/// a linear UNORM texture; leave false for GPU sRGB views or linear data.
/// unlit bypasses all illumination, including emissive, per glTF unlit semantics.
/// Output is linear; the final display pass owns the output transfer function.
/// Base uniform struct: 72 dwords. environment adds PbrEnvironment (12 dwords),
/// shadow adds PbrShadow (20 dwords). Pass matching options to the draw builder.
/// Source images are ordered base-color (if textured), environment, shadow.
pub fn shader3d_pbr_wgsl(
  texture_srgb~ : Bool = false,
  unlit~ : Bool = false,
  environment~ : Bool = false,
  shadow~ : Bool = false,
) -> String {
  pbr_uniform_struct_wgsl(environment, shadow) +
  pbr_brdf_functions_wgsl() +
  "@group(0) @binding(0) var<uniform> uniforms: Uniforms;\n" +
  "@group(0) @binding(1) var tex: texture_2d<f32>;\n" +
  "@group(0) @binding(2) var tex_sampler: sampler;\n\n" +
  (if environment { environment_wgsl() } else { "" }) +
  (if shadow { pbr_shadow_wgsl() } else { "" }) +
  "struct VertexInput {\n" +
  "  @location(0) position: vec3<f32>,\n" +
  "  @location(1) normal: vec3<f32>,\n" +
  "  @location(2) uv: vec2<f32>,\n" +
  "};\n\n" +
  "struct VertexOutput {\n" +
  "  @builtin(position) clip_position: vec4<f32>,\n" +
  "  @location(0) world_normal: vec3<f32>,\n" +
  "  @location(1) uv: vec2<f32>,\n" +
  "  @location(2) world_position: vec3<f32>,\n" +
  "};\n\n" +
  "@vertex fn vs_main(input: VertexInput) -> VertexOutput {\n" +
  "  var out: VertexOutput;\n" +
  "  out.clip_position = uniforms.mvp * vec4<f32>(input.position, 1.0);\n" +
  lit_normal_mat_wgsl() +
  "  out.world_normal = normalize(normal_mat * input.normal);\n" +
  "  out.world_position = (uniforms.model * vec4<f32>(input.position, 1.0)).xyz;\n" +
  "  out.uv = input.uv;\n" +
  "  return out;\n" +
  "}\n\n" +
  "@fragment fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {\n" +
  "  let tex_color = textureSample(tex, tex_sampler, in.uv);\n" +
  (if texture_srgb {
    "  let encoded = tex_color.rgb;\n" +
    "  let linear = select(pow((encoded + vec3<f32>(0.055)) / 1.055, vec3<f32>(2.4)), encoded / 12.92, encoded <= vec3<f32>(0.04045));\n" +
    "  let albedo = linear * uniforms.base_color.rgb;\n"
  } else {
    "  let albedo = tex_color.rgb * uniforms.base_color.rgb;\n"
  }) +
  pbr_fragment_body_wgsl(unlit, environment, shadow) +
  "  return vec4<f32>(color, tex_color.a * uniforms.base_color.a);\n" +
  "}\n"
}

///|
/// WGSL PBR shader without texture (Cook-Torrance BRDF).
/// Base uniform struct: 72 dwords, then optional environment (12) and shadow (20).
/// Source images are ordered environment, shadow when enabled.
pub fn shader3d_pbr_untextured_wgsl(
  unlit~ : Bool = false,
  environment~ : Bool = false,
  shadow~ : Bool = false,
) -> String {
  pbr_uniform_struct_wgsl(environment, shadow) +
  pbr_brdf_functions_wgsl() +
  "@group(0) @binding(0) var<uniform> uniforms: Uniforms;\n\n" +
  (if environment { environment_wgsl() } else { "" }) +
  (if shadow { pbr_shadow_wgsl() } else { "" }) +
  "struct VertexInput {\n" +
  "  @location(0) position: vec3<f32>,\n" +
  "  @location(1) normal: vec3<f32>,\n" +
  "  @location(2) uv: vec2<f32>,\n" +
  "};\n\n" +
  "struct VertexOutput {\n" +
  "  @builtin(position) clip_position: vec4<f32>,\n" +
  "  @location(0) world_normal: vec3<f32>,\n" +
  "  @location(1) world_position: vec3<f32>,\n" +
  "};\n\n" +
  "@vertex fn vs_main(input: VertexInput) -> VertexOutput {\n" +
  "  var out: VertexOutput;\n" +
  "  out.clip_position = uniforms.mvp * vec4<f32>(input.position, 1.0);\n" +
  lit_normal_mat_wgsl() +
  "  out.world_normal = normalize(normal_mat * input.normal);\n" +
  "  out.world_position = (uniforms.model * vec4<f32>(input.position, 1.0)).xyz;\n" +
  "  return out;\n" +
  "}\n\n" +
  "@fragment fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {\n" +
  "  let albedo = uniforms.base_color.rgb;\n" +
  pbr_fragment_body_wgsl(unlit, environment, shadow) +
  "  return vec4<f32>(color, uniforms.base_color.a);\n" +
  "}\n"
}

///|
/// Encode PBR uniform data as 72 dwords:
/// lit(56) + base_color(4) + pbr_params(4) + emissive(4) + camera_pos(4).
/// The Standard profile uses the last two shadow dwords for viewport_height
/// and the receive_shadow disable flag; legacy shadow shaders ignore them.
/// Optional storage must have the exact layout length; overwritten in place.
/// Each queued draw needs its own storage until that frame is submitted.
pub fn pbr_uniform_dwords(
  model : @math3d.Mat4,
  view_projection : @math3d.Mat4,
  lighting : @light3d.LightingEnvironment,
  metallic : Double,
  roughness : Double,
  base_color : @math3d.Vec4,
  emissive : @math3d.Vec3,
  camera_pos : @math3d.Vec3,
  environment~ : PbrEnvironment? = None,
  shadow~ : PbrShadow? = None,
  viewport_height~ : Double = 0.0,
  receive_shadow~ : Bool = true,
  storage~ : Array[Int32]? = None,
) -> Array[Int32] {
  // Allocate the complete layout once. Growing a 56-element JS array to 104
  // for every draw otherwise allocates and copies multiple backing stores.
  let environment_size = if environment is Some(_) { 12 } else { 0 }
  let shadow_size = if shadow is Some(_) { 20 } else { 0 }
  let dwords = lit_uniform_dwords_with_light_dwords(
    model,
    view_projection,
    @light3d.light_uniform_dwords(lighting),
    dword_count=72 + environment_size + shadow_size,
    storage~,
  )
  dwords[56] = f32(base_color.x)
  dwords[57] = f32(base_color.y)
  dwords[58] = f32(base_color.z)
  dwords[59] = f32(base_color.w)
  dwords[60] = f32(metallic)
  dwords[61] = f32(roughness)
  dwords[64] = f32(emissive.x)
  dwords[65] = f32(emissive.y)
  dwords[66] = f32(emissive.z)
  dwords[68] = f32(camera_pos.x)
  dwords[69] = f32(camera_pos.y)
  dwords[70] = f32(camera_pos.z)
  if environment is Some(e) {
    let values = environment_uniforms(e)
    for i in 0..<12 {
      dwords[72 + i] = values[i]
    }
  }
  if shadow is Some(s) {
    let offset = 72 + environment_size
    for i in 0..<16 {
      dwords[offset + i] = f32(s.light_vp.elements[i])
    }
    dwords[offset + 16] = f32(s.bias)
    dwords[offset + 17] = f32(s.texel_size)
    dwords[offset + 18] = f32(viewport_height)
    dwords[offset + 19] = f32(if receive_shadow { 0.0 } else { 1.0 })
  }
  dwords
}
