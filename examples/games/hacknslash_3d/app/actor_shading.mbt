// Actor surfaces use a white sampler. Carry finish and ground occlusion in
// the two unused UV channels so parts can still batch by color after skinning.

///|
fn actor_surface(g : @procedural3d.RigidGeometry, name : String) -> Unit {
  let polish = match name {
    "iron" | "weapon" | "steel" | "shield_iron" | "shield_face" => 0.95
    "brass" | "shield_rim" => 0.82
    "eyes" | "amber eyes" | "clouded_eyes" => -1.0
    "leather" | "bone" | "hat" => 0.23
    _ =>
      if name.has_suffix("_gem") {
        -0.42
      } else if name.has_suffix("_trim") {
        0.85
      } else if name.has_suffix("_shell") {
        0.43
      } else {
        0.0
      }
  }
  for i = 0; i < g.vertices.length(); i = i + 8 {
    g.vertices[i + 6] = polish
    g.vertices[i + 7] = (g.vertices[i + 1] * 1.9).clamp(min=0.0, max=1.0)
  }
}

///|
/// Keep Kagura's vertex skinning, white sampler and instance tint paths.
/// Use a fixed studio light for the glint. Grain follows the bind mesh.
fn actor_shader(source : String) -> String {
  let surface =
    #|  let finish = max(0.0, in.uv.x);
    #|  let glow = max(0.0, -in.uv.x);
    #|  let p = in.rest * vec3f(103.0, 154.0, 97.0);
    #|  let fleck = fract(sin(dot(floor(p), vec3f(13.37, 47.21, 7.39))) * 4365.13);
    #|  let grain = (fleck - 0.5) * 0.18;
    #|  let fill = normalize(vec3f(0.10, 0.61, 0.80));
    #|  let edge = pow(1.0 - clamp(abs(dot(fill, normal)),0.0,1.0), 3.0);
    #|  let glint = max(dot(normal, normalize(fill + light_dir)), 0.0);
    #|  let sheen = pow(glint, 22.0) + 0.45 * pow(glint, 5.0);
    #|  let sky = max(0.0, dot(normal, vec3f(-0.73,0.56,-0.39)));
    #|  let contact = mix(0.48, 1.0, smoothstep(0.0, 1.0, in.uv.y));
    #|  let key = ndotl * (0.91 + grain - finish * 0.42);
    #|  let rim = (0.21 + finish * 0.83) * (edge + sky * sky * 0.59);
    #|  let diffuse = uniforms.light_color.xyz * contact *
    #|    (vec3f(1.03,0.94,0.80) * (key + sheen * finish + glow*0.48)
    #|     + vec3f(0.69,0.91,1.2) * rim);
    #|  let ambient = uniforms.ambient_color.xyz * (0.68 + grain + glow*0.35 - finish*0.22) * contact;
  source
  .replace(
    old="struct VertexOutput {",
    new="struct VertexOutput {\n  @location(4) rest: vec3<f32>,",
  )
  .replace(
    old="out.uv = input.uv;",
    new="out.uv = input.uv;\n  out.rest = input.position;",
  )
  .replace(
    old="  let diffuse = uniforms.light_color.xyz * ndotl;\n  let ambient = uniforms.ambient_color.xyz;",
    new=surface,
  )
}
