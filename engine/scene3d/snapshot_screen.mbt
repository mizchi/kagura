///|
/// The ray under a point of the image, as `(origin, direction)`. `x` and `y`
/// run from 0 at the top left to 1 at the bottom right.
fn screen_ray(
  camera : @camera3d.Camera3D,
  x : Double,
  y : Double,
) -> (@math3d.Vec3, @math3d.Vec3) {
  let forward = camera.target.sub(camera.position).normalize()
  let right = forward.cross(camera.up).normalize()
  let up = right.cross(forward)
  match camera.projection_mode {
    Perspective => {
      let half = @math.tan(camera.fov_y_rad / 2.0)
      let direction = forward
        .add(right.scale((x * 2.0 - 1.0) * half * camera.aspect))
        .add(up.scale((1.0 - y * 2.0) * half))
      (camera.position, direction.normalize())
    }
    Orthographic(left, right_edge, bottom, top) => {
      let origin = camera.position
        .add(right.scale(left + (right_edge - left) * x))
        .add(up.scale(top + (bottom - top) * y))
      (origin, forward)
    }
  }
}

///|
/// Meshes under a point of the image the snapshot's camera draws, nearest
/// first. `x` and `y` are fractions of the image from its top left. Meshes
/// whose bounds contain the eye are left out: they surround the view, so every
/// point would hit them first.
///
/// Uses the same bounds as `raycast`, so a click beside a slanted or hollow
/// mesh can still hit its box.
pub fn Scene3DSnapshot::pick(
  self : Scene3DSnapshot,
  x : Double,
  y : Double,
) -> Array[(String, Double)] raise {
  guard self.camera is Some(camera) else {
    raise Scene3DSnapshotError("pick: the snapshot has no camera")
  }
  let (origin, direction) = screen_ray(camera, x, y)
  self.raycast(origin, direction).filter(hit => hit.1 > 0.0)
}

///|
/// Below this clip-space w a point is at or behind the eye.
let min_clip_w : Double = 1.0e-3

///|
/// Edges of the boxes at and below `path` as the snapshot's camera shows them:
/// `(x1, y1, x2, y2)` in the same fractions as `pick`. Parts behind the eye
/// are cut off; coordinates outside 0..1 are outside the image.
pub fn Scene3DSnapshot::outline(
  self : Scene3DSnapshot,
  path : String,
) -> Array[(Double, Double, Double, Double)] raise {
  guard self.camera is Some(camera) else {
    raise Scene3DSnapshotError("outline: the snapshot has no camera")
  }
  let m = camera.view_projection_matrix().elements
  let segments = []
  for node in self.nodes {
    guard node.path == path || node.path.has_prefix(path + "/") else {
      continue
    }
    guard node.box is Some(b) else { continue }
    // Clip-space x, y and w of the eight corners; bit n of the index is axis n.
    let corners = Array::makei(8, i => {
      let sign = (bit : Int32) => if (i & bit) == 0 { -1.0 } else { 1.0 }
      let h = b.half_extents
      let p = b.center.add(
        b.rotation.rotate_vec3(
          @math3d.Vec3::new(h.x * sign(1), h.y * sign(2), h.z * sign(4)),
        ),
      )
      let row = (r : Int32) => {
        m[r] * p.x + m[4 + r] * p.y + m[8 + r] * p.z + m[12 + r]
      }
      (row(0), row(1), row(3))
    })
    for i in 0..<8 {
      for bit in [1, 2, 4] {
        guard (i & bit) == 0 else { continue }
        let (ax, ay, aw) = corners[i]
        let (bx, by, bw) = corners[i | bit]
        if aw < min_clip_w && bw < min_clip_w {
          continue
        }
        // Where the edge crosses the plane just in front of the eye.
        let cut = (min_clip_w - aw) / (bw - aw)
        let crossing = (ax + (bx - ax) * cut, ay + (by - ay) * cut, min_clip_w)
        let (ax, ay, aw) = if aw < min_clip_w { crossing } else { (ax, ay, aw) }
        let (bx, by, bw) = if bw < min_clip_w { crossing } else { (bx, by, bw) }
        segments.push(
          (
            (ax / aw + 1.0) / 2.0,
            (1.0 - ay / aw) / 2.0,
            (bx / bw + 1.0) / 2.0,
            (1.0 - by / bw) / 2.0,
          ),
        )
      }
    }
  }
  segments
}
