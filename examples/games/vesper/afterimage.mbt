///|
fn blade_trail(
  fx : @fx3d.Batch,
  f : @sim.Fighter,
  boss : Bool,
  root : Mat4,
  sword : Mat4,
) -> Unit {
  let m = f.motion
  let spec = @sim.timing(m)
  let age = (f.tick - spec.frames.contact).to_double()
  if spec.damage == 0 || age < -4 || age > 10 {
    return
  }
  let mass = m == Heavy || m == Crush || m == Cut(3)
  let life = if mass { 6.8 } else { 6.2 }
  let reach = if m == Flare { 3.86 } else { 1.68 }
  let color = rgb(
    if boss {
      0xff4915
    } else if m == Flare {
      0x3dceff
    } else if mass {
      0xffa442
    } else {
      0xffe6a4
    },
  )
  let hot = if mass { 1.16 } else if boss { 0.85 } else { 1.02 }
  let intensity = hot * ease((age + 5.0) / 3.2) * (1.0 - ease((age - 3) / 6))
  let scale = if boss { 1.71 } else { 1.0 }
  // Resample the same transform used by the hand instead of rotating a flat
  // arc around the current grip. This works across frames skipped by the host.
  fx.ribbon(32, color, fn(k) {
    let back = k * life
    let sample = if k == 0 {
      sword
    } else {
      let past = sample_stroke(f, f.tick.to_double() - back, boss)
      let dist = if boss {
        (
          (age + 10).clamp(min=0, max=10) -
          (age - back + 10).clamp(min=0, max=10)
        ) *
        (if m == Lunge { 0.218 } else { 0.047 })
      } else {
        @sim.advance_at(-age) - @sim.advance_at(back - age)
      }
      let base = tr(@sim.facing(f.yaw).scale(-dist)).multiply(root)
      past.sword(past.torso(base), f.yaw, scale)
    }
    let energy = intensity *
      (1 - k) *
      (1 - k * 0.37) *
      ease((age - back + 5.2) / 2.1)
    let width = (if mass { 1.31 } else { 1.08 }) * (1 - 0.76 * k)
    let tip = reach - 0.15 * k * k
    {
      a: point(sample, v(0, 0, -tip + width * 0.86)),
      b: point(sample, v(0, 0, -tip - width * 0.14)),
      intensity: energy,
    }
  })
}

///|
/// Long hot streaks scatter along the cutting plane; the smaller fragments
/// fall away under gravity. The flash dies before the heavy swing resumes.
fn impact_sparks(fx : @fx3d.Batch, b : @sim.Burst, eye : Vec3) -> Unit {
  let normal = eye.sub(b.origin).normalize()
  let right = Vec3::unit_y().cross(normal).normalize()
  let up = normal.cross(right)
  let age = b.age.to_double()
  let power = 0.55 + b.force.to_double() * 0.09
  let color = rgb(b.color)
  let p = b.origin.add(normal.scale(0.09))
  let vertical = b.cause == Heavy || b.cause == Crush
  let sweep = if vertical {
    up.add(right.scale(0.39))
  } else if b.cause == Cut(2) {
    right.add(up.scale(-0.4))
  } else {
    right.add(up.scale(0.47))
  }
  let heat = @math.exp(-age * 0.36)
  if b.force > 0 && age < 10 {
    let size = (0.74 + 0.056 * age) * power
    fx.sprite(
      p,
      sweep.scale(size * 1.5),
      normal.cross(sweep).scale(0.085),
      v(1, 0.97, 0.8).scale(heat),
    )
    fx.sprite(p, right.scale(size), up.scale(size), color.scale(heat * 0.83))
  }
  for j in 1..<=54 {
    let len = 9.0 + noise(j + 11) * 19
    let u = age / len
    if u >= 1 {
      continue
    }
    let a = j.to_double() * 2.39996
    let dir = right.scale(@math.cos(a)).add(up.scale(@math.sin(a)))
    let d = dir
      .add(sweep.scale(noise(j + 42) - 0.5))
      .add(normal.scale(noise(j + 27) * 0.7))
    let streak = j % 4 == 0 && b.force > 0
    let speed = (0.039 + noise(j) * 0.153 + (if streak { 0.087 } else { 0.0 })) *
      power
    let path = (age + 1.5) / (1 + age * 0.068)
    let tip = p.add(d.scale(speed * path)).add(v(0, -age * age * 0.0023, 0))
    let tangent = d.scale(speed * (1.0 - u)).sub(v(0, age * 0.004, 0))
    let edge = normal.cross(tangent).normalize()
    let tail = tangent.scale(0.53 + 1.17 * noise(j * 17))
    let tint = if streak { v(1, 0.97, 0.79) } else { color }
    let width = if streak { 0.06 } else { 0.038 }
    fx.sprite(tip, tail, edge.scale((1 - u) * width), tint.scale(1.0 - u))
  }
}
