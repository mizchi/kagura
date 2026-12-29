// Styles for the playground. The renderer also accepts a flat RGB draw list.
fn paint(p: vec2f, s: Shape, rgb: vec3f) -> vec4f {
  let r = s.paint.y;
  let style = u32(s.paint.w);
  if (style == 3u) {
    let grid = length(fract(p / 0.5 + 0.5) - 0.5);
    let dots = 1.0 - smoothstep(0.019, 0.061, grid);
    let glow = max(0.0, 1.0 - length(p / s.rect.zw) * 0.8);
    return vec4f(rgb + vec3f(0.026, 0.051, 0.092) * glow + dots * 0.105, 1.0);
  }
  if (style == 2u) {
    let q = abs(p / r);
    let ring = length(q);
    let star = 1.0 - smoothstep(0.49, 0.55, q.x + q.y + 4.0 * q.x * q.y);
    let rim = smoothstep(0.69, 0.75, ring) - smoothstep(0.79, 0.84, ring);
    let base = mix(rgb * 0.21, rgb, star + rim);
    return vec4f(base, 1.0);
  }
  if (style == 1u) {
    let q = p / r;
    let z = sqrt(max(0.0, 1.0 - dot(q, q)));
    let n = vec3f(q, z);
    let light = dot(n, vec3f(-0.48, 0.67, 0.56));
    let shine = 1.0 - smoothstep(0.10, 0.205, length((q - vec2f(-0.36, 0.48)) * vec2f(0.85, 1.2)));
    let glint = 1.0 - smoothstep(0.02, 0.085, length(q - vec2f(-0.12, 0.61)));
    let edge = pow(1.0 - z, 2.5);
    let reflection = smoothstep(0.25, 0.92, -q.y) * smoothstep(0.0, 0.45, z);
    var c = rgb * (0.76 + light * 0.34 + reflection * 0.41);
    c += vec3f(0.25, 0.20, 0.28) * edge + pow(max(light, 0.0), 6.0) * 0.12;
    return vec4f(mix(c, vec3f(1.0), 0.88 * shine + 0.7 * glint), 1.0);
  }
  return vec4f(rgb, 1.0);
}
