// UV origin is top left. Geometry is centred, +Y up, in world units.
struct Sprite { rect: vec4f, uv: vec4f, paint: vec4f, resources: vec4f }
struct Sprites { view: vec4f, items: array<Sprite, 240> }
@group(0) @binding(0) var<uniform> frame: Sprites;
@group(0) @binding(1) var atlas: texture_2d<f32>;
@group(0) @binding(2) var atlasSampler: sampler;
struct Vertex {
  @builtin(position) position: vec4f,
  @location(0) uv: vec2f,
  @location(1) color: vec4f,
}
@vertex fn vs_main(@location(0) corner: vec2f, @builtin(instance_index) id: u32) -> Vertex {
  let s = frame.items[id];
  let xy = corner * s.rect.zw * 0.5;
  let a = s.paint.x;
  let rotated = mat2x2f(cos(a), sin(a), -sin(a), cos(a)) * xy;
  let clip = (s.rect.xy + rotated) * 2.0 / frame.view.xy - 1.0;
  let uv = s.uv.xy + (corner * vec2f(0.5, -0.5) + 0.5) * s.uv.zw;
  let rgb = u32(s.paint.y);
  let tint = vec3f(vec3u(rgb >> 16u, rgb >> 8u, rgb) & vec3u(255u)) / 255.0;
  return Vertex(vec4f(clip, 0.0, 1.0), uv, vec4f(tint, s.paint.z));
}
@fragment fn fs_main(v: Vertex) -> @location(0) vec4f {
  return textureSample(atlas, atlasSampler, v.uv) * v.color;
}
