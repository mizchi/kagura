// Shallow convex diamond for articulated plates, folds, eye sockets and jewels.
// The back is inset into the parent mesh. The ridge faces +Z.

///|
fn facet(
  mesh : @procedural3d.RigidGeometry,
  joint : Int32,
  x : Double,
  y : Double,
  z : Double,
  width : Double,
  rise : Double,
  drop : Double,
  relief : Double,
) -> Unit {
  let v = @math3d.Vec3::new
  let top = v(x, y + rise, z)
  let bottom = v(x, y - drop, z)
  let left = v(x - width, y, z)
  let right = v(x + width, y, z)
  let center = v(x, y, z + relief)
  mesh.triangle(top, left, center, joint)
  mesh.triangle(left, bottom, center, joint)
  mesh.triangle(bottom, right, center, joint)
  mesh.triangle(right, top, center, joint)
}

///|
/// Folded cloth has two visible sides, including during a turn.
fn drape(
  mesh : @procedural3d.RigidGeometry,
  joint : Int32,
  a : @math3d.Vec3,
  b : @math3d.Vec3,
  c : @math3d.Vec3,
  d : @math3d.Vec3,
) -> Unit {
  mesh.quad(a, b, c, d, joint)
  mesh.quad(d, c, b, a, joint)
}

///|
/// A tapered, pointed silhouette without a degenerate cap at the tip.
fn spur(
  mesh : @procedural3d.RigidGeometry,
  joint : Int32,
  base : @math3d.Vec3,
  tip : @math3d.Vec3,
  radius : Double,
) -> Unit {
  let axis = tip.sub(base).normalize()
  let normal = if axis.z.abs() < 0.9 {
    @math3d.Vec3::unit_z()
  } else {
    @math3d.Vec3::unit_y()
  }
  let u = axis.cross(normal).normalize().scale(radius)
  let v = axis.cross(u)
  let points = [base.add(u), base.add(v), base.sub(u), base.sub(v)]
  for i in 0..<4 {
    mesh.triangle(points[i], points[(i + 1) % 4], tip, joint)
  }
}
