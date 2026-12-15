///|
/// A deterministic radial flash with falling sparks. Progress runs from 0 to 1.
pub fn Batch::burst(
  self : Batch,
  p : @math3d.Vec3,
  color : @math3d.Vec3,
  radius : Double,
  progress : Double,
  count : Int32,
) -> Unit {
  if progress < 0 || progress >= 1 || radius <= 0 || count <= 0 {
    return
  }
  let fade = 1.0 - progress
  let flash = fade * fade * fade
  self.glow(p, radius * 1.65, color.scale(1.2 * flash))
  self.glow(p, radius * 0.68, @math3d.Vec3::new(2.8, 2.4, 2.0).scale(flash))
  self.sprite(
    p,
    self.right.scale(radius * 1.7),
    self.up.scale(0.085),
    color.scale(2.4 * flash),
  )
  for i in 0..<count {
    if self.vertices.length() / @mesh3d.vertex3d_stride + 4 > self.limit {
      break
    }
    let a = i.to_double() * 2.39996
    let seed = ((i * 79 + 11) % 61).to_double() / 61.0
    let t = progress * (0.82 + 0.48 * seed)
    if t >= 1.0 {
      continue
    }
    let speed = radius * (0.45 + 0.64 * seed)
    let dx = @math.cos(a) * speed
    let dz = @math.sin(a) * speed
    let lift = 0.45 + (i * 31 % 11).to_double() * 0.20
    let pos = p.add(@math3d.Vec3::new(dx * t, lift * t - 2.3 * t * t, dz * t))
    let velocity = @math3d.Vec3::new(dx, lift - 4.6 * t, dz)
    let intensity = fade * (0.54 + seed) * 0.76
    self.streak(
      pos,
      velocity.scale(0.21 * fade),
      0.048,
      color.scale(2.8 * intensity),
    )
    if i % 3 == 0 {
      self.glow(pos, 0.34, color.scale(0.63 * intensity))
    }
  }
}
