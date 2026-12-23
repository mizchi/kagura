///|
/// An observer camera kept apart from the camera the game owns.
///
/// Games pass their camera through `view_camera` where they start drawing.
/// Only that drawing sees the observer; aiming, culling decisions and anything
/// else computed in `update` keep using the player's camera.
pub struct ViewCamera {
  /// The game's own camera at the last draw.
  mut player : @camera3d.Camera3D?
  mut free : @camera3d.OrbitCamera?
}

///|
pub fn ViewCamera::new() -> ViewCamera {
  { player: None, free: None, }
}

///|
fn camera_aspect(camera : @camera3d.Camera3D) -> Double {
  match camera.projection_mode {
    Perspective => camera.aspect
    Orthographic(left, right, bottom, top) => {
      let ratio = (right - left) / (top - bottom)
      if ratio.is_nan() || ratio.is_inf() {
        1.0
      } else {
        ratio.abs()
      }
    }
  }
}

///|
/// Same eye and target as `camera`. The observer always keeps +Y up, so a
/// rolled camera is straightened, and an orthographic one becomes perspective.
fn orbit_from(camera : @camera3d.Camera3D) -> @camera3d.OrbitCamera {
  let offset = camera.position.sub(camera.target)
  let distance = offset.length()
  let (yaw, pitch) = if distance > 0.0 {
    (
      @math.atan2(offset.x, offset.z),
      @math.asin((offset.y / distance).clamp(min=-1.0, max=1.0)),
    )
  } else {
    (0.0, 0.0)
  }
  @camera3d.OrbitCamera::new(
    camera.target,
    distance.max(min_distance),
    yaw,
    pitch,
    match camera.projection_mode {
      Perspective => camera.fov_y_rad
      Orthographic(_, _, _, _) => @math.PI / 4.0
    },
    camera_aspect(camera),
    // Orthographic cameras may use near <= 0, which perspective cannot.
    if camera.near > 0.0 {
      camera.near
    } else {
      0.1
    },
    camera.far,
  )
}

///|
let min_distance : Double = 0.1

///|
/// How far past the player's far plane the observer still sees, in units of
/// that plane. Stepping back from the scene must not clip it away.
let far_reach : Double = 4.0

///|
/// The camera to draw with: `player` itself, or the observer while detached.
pub fn ViewCamera::resolve(
  self : ViewCamera,
  player : @camera3d.Camera3D,
) -> @camera3d.Camera3D {
  self.player = Some(player)
  guard self.free is Some(free) else { return player }
  let camera = free.to_camera3d()
  @camera3d.Camera3D::new_perspective(
    camera.position,
    camera.target,
    camera.up,
    camera.fov_y_rad,
    // The window may be resized while detached.
    camera_aspect(player),
    camera.near,
    camera.far * far_reach,
  )
}

///|
pub fn ViewCamera::is_detached(self : ViewCamera) -> Bool {
  self.free is Some(_)
}

///|
/// Start observing from where the player's camera is. False before the first
/// draw. Calling it again returns the observer to the player's viewpoint.
pub fn ViewCamera::detach(self : ViewCamera) -> Bool {
  guard self.player is Some(player) else { return false }
  self.free = Some(orbit_from(player))
  true
}

///|
pub fn ViewCamera::attach(self : ViewCamera) -> Unit {
  self.free = None
}

///|
pub fn ViewCamera::orbit(
  self : ViewCamera,
  yaw : Double,
  pitch : Double,
) -> Unit {
  self.free = self.free.map(c => c.orbit(yaw, pitch))
}

///|
/// Move eye and target together, in metres along the camera's own axes.
/// Forward stays level so flying over the ground keeps its height.
pub fn ViewCamera::fly(
  self : ViewCamera,
  right : Double,
  up : Double,
  forward : Double,
) -> Unit {
  self.free = self.free.map(c => {
    let level = @math3d.Vec3::new(-@math.sin(c.yaw), 0.0, -@math.cos(c.yaw))
    let side = @math3d.Vec3::new(@math.cos(c.yaw), 0.0, -@math.sin(c.yaw))
    c.with_target(
      c.target
      .add(level.scale(forward))
      .add(side.scale(right))
      .add(@math3d.Vec3::unit_y().scale(up)),
    )
  })
}

///|
/// Slide along the screen. Amounts are fractions of the view height at the
/// target, so a drag follows the pointer at any distance.
pub fn ViewCamera::pan(self : ViewCamera, right : Double, up : Double) -> Unit {
  self.free = self.free.map(c => {
    let height = 2.0 * c.distance * @math.tan(c.fov_y_rad / 2.0)
    c.pan(right * height, up * height)
  })
}

///|
/// Multiply the distance to the target.
pub fn ViewCamera::dolly(self : ViewCamera, factor : Double) -> Unit {
  self.free = self.free.map(c => {
    c.with_distance((c.distance * factor).max(min_distance))
  })
}

///|
/// Look at a ball from the current direction, detaching first if needed.
/// False when there is no camera yet or the ball is not finite.
pub fn ViewCamera::focus(
  self : ViewCamera,
  center : @math3d.Vec3,
  radius : Double,
) -> Bool {
  for value in [center.x, center.y, center.z, radius] {
    if value.is_nan() || value.is_inf() {
      return false
    }
  }
  if self.free is None && !self.detach() {
    return false
  }
  self.free = self.free.map(c => {
    // The narrower of the two view angles decides what fits.
    let half_y = c.fov_y_rad / 2.0
    let half_x = @math.atan(@math.tan(half_y) * c.aspect)
    let fit = radius.max(0.25) / @math.sin(half_y.min(half_x))
    c.with_target(center).with_distance(fit * 1.2)
  })
  true
}

///|
fn vec_json(v : @math3d.Vec3) -> Json {
  [Json(v.x), Json(v.y), Json(v.z)]
}

///|
fn pose_json(camera : @camera3d.Camera3D) -> Json {
  { "position": vec_json(camera.position), "target": vec_json(camera.target) }
}

///|
/// Player and current viewpoint, in world space.
pub fn ViewCamera::to_json(self : ViewCamera) -> Json {
  {
    "detached": Json(self.is_detached()),
    "player": match self.player {
      Some(camera) => pose_json(camera)
      None => Json::null()
    },
    "view": match (self.free, self.player) {
      (Some(camera), _) => pose_json(camera.to_camera3d())
      (None, Some(camera)) => pose_json(camera)
      (None, None) => Json::null()
    },
  }
}

///|
let shared : ViewCamera = ViewCamera::new()

///|
let registered : Ref[Bool] = Ref(false)

///|
/// Call where drawing starts and use the result for everything on screen.
/// Returns `player` unchanged until devtools detach the view.
///
/// Pass only the main camera; shadow, minimap and other secondary cameras
/// keep their own.
pub fn view_camera(player : @camera3d.Camera3D) -> @camera3d.Camera3D {
  if !registered.val {
    registered.val = true
    register(shared)
  }
  shared.resolve(player)
}
