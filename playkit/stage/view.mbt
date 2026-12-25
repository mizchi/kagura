///|
/// Right-handed: +X right, +Y up, -Z away from a camera that looks along -Z.
pub fn vec(x : Double, y : Double, z : Double) -> @math3d.Vec3 {
  @math3d.Vec3::new(x, y, z)
}

///|
/// A rotation in radians. Positive yaw turns -Z toward -X, positive pitch
/// raises -Z, positive roll raises +X.
pub fn turn(
  yaw~ : Double = 0.0,
  pitch~ : Double = 0.0,
  roll~ : Double = 0.0,
) -> @math3d.Quaternion {
  let about = (axis : @math3d.Vec3, angle : Double) => {
    @math3d.Quaternion::from_axis_angle(axis, angle)
  }
  about(vec(0.0, 1.0, 0.0), yaw)
  .multiply(about(vec(1.0, 0.0, 0.0), pitch))
  .multiply(about(vec(0.0, 0.0, 1.0), roll))
}

///|
/// The rotation that turns -Z, the front of a model, along `direction`.
pub fn facing(direction : @math3d.Vec3) -> @math3d.Quaternion {
  let length = direction.length()
  if length < 1.0e-9 {
    return @math3d.Quaternion::identity()
  }
  turn(
    yaw=@math.atan2(-direction.x, -direction.z),
    pitch=@math.asin((direction.y / length).clamp(min=-1.0, max=1.0)),
  )
}

///|
/// Where the player looks from. `step` uses the same view as `draw` to turn the
/// pointer into a place in the world.
pub struct View {
  camera : @camera3d.Camera3D
  /// Size of the picture in logical pixels.
  width : Double
  height : Double
  priv matrix : @math3d.Mat4
}

///|
/// `fov` is the vertical angle in degrees.
pub fn View::new(
  eye : @math3d.Vec3,
  target : @math3d.Vec3,
  fov~ : Double = 45.0,
  width~ : Double = 960.0,
  height~ : Double = 540.0,
) -> View {
  let toward = target.sub(eye).normalize()
  // Looking straight down, "up" on the screen is -Z.
  let up = if toward.y.abs() > 0.999 {
    vec(0.0, 0.0, -1.0)
  } else {
    vec(0.0, 1.0, 0.0)
  }
  View::of_camera(
    @camera3d.Camera3D::new_perspective(
      eye,
      target,
      up,
      fov * @math.PI / 180.0,
      width / height,
      0.1,
      500.0,
    ),
    width,
    height,
  )
}

///|
fn View::of_camera(
  camera : @camera3d.Camera3D,
  width : Double,
  height : Double,
) -> View {
  { camera, width, height, matrix: camera.view_projection_matrix(), }
}

///|
/// The same picture size, looking from `eye` at `target`: for the shots of a
/// cutscene. Without `fov` the angle stays as well.
pub fn View::framing(
  self : View,
  eye : @math3d.Vec3,
  target : @math3d.Vec3,
  fov? : Double,
) -> View {
  View::new(
    eye,
    target,
    fov=fov.unwrap_or(self.camera.fov_y_rad * 180.0 / @math.PI),
    width=self.width,
    height=self.height,
  )
}

///|
/// So that a cutscene can take the camera from one view to another.
pub impl @cutscene.Blend for View with fn blend(self, other, t) {
  View::of_camera(self.camera.blend(other.camera, t), self.width, self.height)
}

///|
/// Canvas position of a place in the world, or None behind the camera.
pub fn View::screen(self : View, at : @math3d.Vec3) -> (Double, Double)? {
  let clip = self.matrix.mul_vec4(@math3d.Vec4::from_vec3(at, 1.0))
  if clip.w <= 1.0e-6 {
    return None
  }
  Some(
    (
      (clip.x / clip.w + 1.0) / 2.0 * self.width,
      (1.0 - clip.y / clip.w) / 2.0 * self.height,
    ),
  )
}

///|
/// Direction from the camera through a canvas position.
pub fn View::ray(self : View, x : Double, y : Double) -> @math3d.Vec3 {
  let forward = self.camera.target.sub(self.camera.position).normalize()
  let right = forward.cross(self.camera.up).normalize()
  let up = right.cross(forward)
  let reach = @math.tan(self.camera.fov_y_rad / 2.0)
  let across = (x / self.width * 2.0 - 1.0) * reach * self.width / self.height
  let above = (1.0 - y / self.height * 2.0) * reach
  forward.add(right.scale(across)).add(up.scale(above)).normalize()
}

///|
/// The point under a canvas position on the horizontal plane at `height`, or
/// None when that position shows the sky.
pub fn View::ground(
  self : View,
  x : Double,
  y : Double,
  height~ : Double = 0.0,
) -> @math3d.Vec3? {
  let eye = self.camera.position
  let toward = self.ray(x, y)
  if toward.y.abs() < 1.0e-9 {
    return None
  }
  let distance = (height - eye.y) / toward.y
  if distance <= 0.0 {
    None
  } else {
    Some(eye.add(toward.scale(distance)))
  }
}
