///|
/// The light is the same on the GPU and in the CPU preview: a soft ambient that
/// is brighter from above, plus the sun where no shadow falls. A face turned to
/// the sun shows about the color it was given.
let ambient_below : Double = 0.34

///|
let ambient_above : Double = 0.60

///|
let sun_strength : Double = 0.55

///|
/// How much nearer the sun a shadow has to start, as a share of the scene, and
/// how many times more on a face that the sun only grazes.
let shadow_bias : Double = 0.0015

///|
let shadow_slope : Double = 5.0

///|
fn solid_wgsl() -> String {
  (
    #|struct Uniforms {
    #|  view_projection: mat4x4f,
    #|  model: mat4x4f,
    #|  normal: mat4x4f,
    #|  sun_matrix: mat4x4f,
    #|  color: vec4f,
    #|  sun: vec4f,
    #|};
    #|@group(0) @binding(0) var<uniform> uniforms: Uniforms;
    #|@group(0) @binding(1) var shadow_map: texture_2d<f32>;
    #|@group(0) @binding(2) var shadow_sampler: sampler;
    #|struct VertexInput {
    #|  @location(0) position: vec3<f32>,
    #|  @location(1) normal: vec3<f32>,
    #|  @location(2) uv: vec2<f32>,
    #|};
    #|struct VertexOutput {
    #|  @builtin(position) clip_position: vec4f,
    #|  @location(0) world: vec3f,
    #|  @location(1) normal: vec3f,
    #|};
    #|@vertex fn vs_main(input: VertexInput) -> VertexOutput {
    #|  var out: VertexOutput;
    #|  let world = uniforms.model * vec4f(input.position, 1.0);
    #|  out.world = world.xyz;
    #|  out.clip_position = uniforms.view_projection * world;
    #|  out.normal = (uniforms.normal * vec4f(input.normal, 0.0)).xyz;
    #|  return out;
    #|}
    #|fn sunlit(world: vec3f, facing: f32) -> f32 {
    #|  let at = (uniforms.sun_matrix * vec4f(world, 1.0)).xyz;
    #|  let uv = vec2f(at.x * 0.5 + 0.5, 0.5 - at.y * 0.5);
    #|  let size = vec2f(textureDimensions(shadow_map));
    #|  var lit = 0.0;
    #|  for (var i = 0; i < 9; i++) {
    #|    let offset = vec2f(f32(i % 3) - 1.0, f32(i / 3) - 1.0);
    #|    let spot = (floor(uv * size + offset) + 0.5) / size;
    #|    let packed = textureSampleLevel(shadow_map, shadow_sampler, spot, 0.0).rgb;
    #|    let depth = dot(packed, vec3f(65536.0, 256.0, 1.0)) * (255.0 / 16777215.0);
  ) +
  "\n    let bias = \{shadow_bias} * (1.0 + \{shadow_slope} * (1.0 - facing));\n" +
  "    lit += select(0.0, 1.0, at.z - bias <= depth);\n" +
  (
    #|  }
    #|  if (any(uv < vec2f(0.0)) || any(uv > vec2f(1.0))) { return 1.0; }
    #|  return lit / 9.0;
    #|}
    #|@fragment fn fs_main(in: VertexOutput) -> @location(0) vec4f {
    #|  if (uniforms.sun.w > 0.5) { return uniforms.color; }
    #|  let normal = normalize(in.normal);
    #|  let facing = max(dot(normal, -uniforms.sun.xyz), 0.0);
  ) +
  "\n  let ambient = mix(\{ambient_below}, \{ambient_above}, normal.y * 0.5 + 0.5);\n" +
  "  let light = ambient + \{sun_strength} * facing * sunlit(in.world, facing);\n" +
  (
    #|  return vec4f(uniforms.color.rgb * light, uniforms.color.a);
    #|}
  )
}
