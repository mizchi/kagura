///|
/// Faceted geometry. The untextured pipeline uses UV for RGB24 and a material ID.
using @sim {v}

///|
using @math3d {type Vec3, type Mat4}

///|
const Stone = 0

///|
const Light = 1

///|
const Metal = 2

///|
const Cloth = 3

///|
const Ground = 4

///|
const Mantle = 5

///|
const Leaf = 6

///|
const Flame = 7

///|
fn rgb(hex : Int32) -> Vec3 {
  v(
    ((hex >> 16) & 255).to_double(),
    ((hex >> 8) & 255).to_double(),
    (hex & 255).to_double(),
  ).scale(1.0 / 255)
}

///|
fn tr(p : Vec3) -> Mat4 {
  Mat4::translation(p.x, p.y, p.z)
}

///|
fn world(p : Vec3, yaw : Double, scale~ : Double = 1) -> Mat4 {
  tr(p)
  .multiply(Mat4::rotation_y(-yaw))
  .multiply(Mat4::scaling(scale, scale, scale))
}

///|
fn point(m : Mat4, p : Vec3) -> Vec3 {
  let q = m.mul_vec4(@math3d.Vec4::from_vec3(p, 1))
  v(q.x, q.y, q.z)
}

///|
priv struct Sculpt {
  vertices : Array[Double]
  indices : Array[Int32]
}

///|
fn sculpt() -> Sculpt {
  { vertices: [], indices: [], }
}

///|
fn Sculpt::tri(
  self : Sculpt,
  a : Vec3,
  b : Vec3,
  c : Vec3,
  color : Int32,
  mat~ : Int32 = Stone,
) -> Unit {
  let n = b.sub(a).cross(c.sub(a)).normalize()
  for p in [a, b, c] {
    self.indices.push(self.indices.length())
    @mesh3d.push_vertex(
      self.vertices,
      p.x,
      p.y,
      p.z,
      n.x,
      n.y,
      n.z,
      color.to_double(),
      mat.to_double(),
    )
  }
}

///|
fn Sculpt::quad(
  self : Sculpt,
  a : Vec3,
  b : Vec3,
  c : Vec3,
  d : Vec3,
  color : Int32,
  mat~ : Int32 = Stone,
) -> Unit {
  self.tri(a, b, c, color, mat~)
  self.tri(a, c, d, color, mat~)
}

///|
/// Section rings in the plane perpendicular to the bone, bevels share the same basis.
fn Sculpt::tube(
  self : Sculpt,
  a : Vec3,
  b : Vec3,
  r : Double,
  s : Double,
  color : Int32,
  sides~ : Int32 = 8,
  depth~ : Double = 1,
  mat~ : Int32 = Stone,
  caps~ : Bool = true,
) -> Unit {
  let axis = b.sub(a).normalize()
  let x = if axis.z.abs() > 0.98 {
    axis.cross(Vec3::unit_y())
  } else {
    axis.cross(Vec3::unit_z())
  }
  let x = x.normalize()
  let z = x.cross(axis).scale(depth)
  fn offset(i : Int32) -> Vec3 {
    let t = (i.to_double() + 0.5) * 2 * @math.PI / sides.to_double()
    x.scale(@math.cos(t)).add(z.scale(@math.sin(t)))
  }
  for i in 0..<sides {
    let p = offset(i)
    let q = offset(i + 1)
    let ap = a.add(p.scale(r))
    let aq = a.add(q.scale(r))
    let bp = b.add(p.scale(s))
    let bq = b.add(q.scale(s))
    self.tri(ap, bp, aq, color, mat~)
    if s > 0 {
      self.tri(aq, bp, bq, color, mat~)
    }
    if caps {
      self.tri(a, ap, aq, color, mat~)
      if s > 0 {
        self.tri(b, bq, bp, color, mat~)
      }
    }
  }
}

///|
fn Sculpt::band(
  self : Sculpt,
  y : Double,
  h : Double,
  r : Double,
  s : Double,
  color : Int32,
  depth~ : Double = 1,
  mat~ : Int32 = Metal,
  sides~ : Int32 = 12,
) -> Unit {
  self.tube(v(0, y, 0), v(0, y + h, 0), r, s, color, depth~, mat~, sides~)
}

///|
fn Sculpt::box(
  self : Sculpt,
  p : Vec3,
  w : Double,
  h : Double,
  d : Double,
  color : Int32,
  mat~ : Int32 = Stone,
) -> Unit {
  self.tube(
    p.sub(v(0, h / 2, 0)),
    p.add(v(0, h / 2, 0)),
    w * 0.7071,
    w * 0.7071,
    color,
    sides=4,
    depth=d / w,
    mat~,
  )
}

///|
fn Sculpt::finish(self : Sculpt) -> @mesh3d.Mesh3D {
  let mesh = @mesh3d.Mesh3D::new(self.vertices, self.indices)
  @hooks.register_static_geometry(mesh.vertex_data, mesh.indices)
  mesh
}

///|
priv struct Batch {
  data : @draw3d.InstancedMeshBatch
  mesh : @mesh3d.Mesh3D
}

///|
fn batch(mesh : @mesh3d.Mesh3D) -> Batch {
  { data: @draw3d.InstancedMeshBatch::new(mesh), mesh, }
}

///|
fn Batch::put(
  self : Batch,
  model : Mat4,
  hex~ : Int32 = 0xffffff,
  power~ : Double = 1,
) -> Unit {
  self.data.push(model, color=@math3d.Vec4::from_vec3(rgb(hex).scale(power), 1))
}

///|
/// Align a mesh that runs from Z = -1 to +1 with a world-space segment.
fn Batch::link(
  self : Batch,
  a : Vec3,
  b : Vec3,
  r : Double,
  hex : Int32,
) -> Unit {
  ignore(
    self.data.push_segment(a, b, r, color=@math3d.Vec4::from_vec3(rgb(hex), 1)),
  )
}

///|
fn beam_mesh(mat : Int32) -> @mesh3d.Mesh3D {
  let s = sculpt()
  s.tube(v(0, 0, -1), v(0, 0, 1), 1, 0.81, 0xffffff, mat~)
  s.finish()
}

///|
fn noise(i : Int32) -> Double {
  let a = @math.sin(i.to_double() * 73.156 + 143.65) * 4318.731
  a - @math.floor(a)
}
