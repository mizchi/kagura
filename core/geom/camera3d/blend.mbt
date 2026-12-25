///|
/// The same lens and screen, looking from `eye` at `target`.
pub fn Camera3D::framing(
  self : Camera3D,
  eye : @math3d.Vec3,
  target : @math3d.Vec3,
  fov_y_rad~ : Double = self.fov_y_rad,
) -> Camera3D {
  { ..self, position: eye, target, fov_y_rad, }
}

///|
/// `self` at 0 and `other` at 1. The camera travels in a straight line, and
/// turns as on a tripod: around `up` by the shorter way, and separately up or
/// down. So two level cameras stay level in between. There is nothing between a
/// perspective and an orthographic camera; that is a cut to `other`.
pub fn Camera3D::blend(
  self : Camera3D,
  other : Camera3D,
  t : Double,
) -> Camera3D {
  if t <= 0.0 {
    return self
  }
  if t >= 1.0 {
    return other
  }
  let mix = (a : Double, b : Double) => a + (b - a) * t
  let projection_mode = match (self.projection_mode, other.projection_mode) {
    (Perspective, Perspective) => ProjectionMode::Perspective
    (Orthographic(a, b, c, d), Orthographic(e, f, g, h)) =>
      Orthographic(mix(a, e), mix(b, f), mix(c, g), mix(d, h))
    _ => return other
  }
  let from = self.target.sub(self.position)
  let to = other.target.sub(other.position)
  let position = self.position.lerp(other.position, t)
  let ahead = turn_between(from.normalize(), to.normalize(), self.up, t)
  {
    position,
    target: position.add(ahead.scale(mix(from.length(), to.length()))),
    up: self.up.lerp(other.up, t),
    fov_y_rad: mix(self.fov_y_rad, other.fov_y_rad),
    aspect: mix(self.aspect, other.aspect),
    near: mix(self.near, other.near),
    far: mix(self.far, other.far),
    projection_mode,
  }
}

///|
/// The shortest arc would instead look at the sky or the ground on its way to
/// what is behind.
fn turn_between(
  from : @math3d.Vec3,
  to : @math3d.Vec3,
  up : @math3d.Vec3,
  t : Double,
) -> @math3d.Vec3 {
  let up = up.normalize()
  let flat = (v : @math3d.Vec3) => v.sub(up.scale(v.dot(up)))
  let level = (v : @math3d.Vec3) => flat(v).length() > 0.000001
  // Straight up or down has no heading, so it takes that of the other.
  let (a, b) = match (level(from), level(to)) {
    (true, true) => (flat(from), flat(to))
    (true, false) => (flat(from), flat(from))
    (false, true) => (flat(to), flat(to))
    (false, false) => return to
  }
  let (a, b) = (a.normalize(), b.normalize())
  let turn = @math.atan2(up.dot(a.cross(b)), a.dot(b))
  // Both ways to the opposite direction are as short. Always take the same one,
  // or rounding would decide, and differently in each frame.
  let turn = if turn < -@math.PI + 0.000001 {
    turn + 2.0 * @math.PI
  } else {
    turn
  }
  let pitch = (v : @math3d.Vec3) => {
    @math.asin(v.dot(up).clamp(min=-1.0, max=1.0))
  }
  let pitch = pitch(from) + (pitch(to) - pitch(from)) * t
  @math3d.Quaternion::from_axis_angle(up, turn * t)
  .rotate_vec3(a)
  .scale(@math.cos(pitch))
  .add(up.scale(@math.sin(pitch)))
}
