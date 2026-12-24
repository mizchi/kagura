///|
/// Build one batch per view. Draw commands retain the geometry arrays.
pub struct Batch {
  right : @math3d.Vec3
  up : @math3d.Vec3
  priv vertices : Array[Double]
  priv indices : Array[Int32]
  priv limit : Int32
  priv double_sided : Bool
}

///|
/// Derive camera axes from a rigid world-to-view matrix.
pub fn Batch::new(
  view : @math3d.Mat4,
  max_vertices~ : Int32 = 8192,
  double_sided~ : Bool = false,
) -> Batch {
  let m = view.elements
  {
    vertices: [],
    indices: [],
    right: @math3d.Vec3::new(m[0], m[4], m[8]),
    up: @math3d.Vec3::new(m[1], m[5], m[9]),
    limit: max_vertices.max(0),
    double_sided,
  }
}

///|
fn Batch::vertex(
  self : Batch,
  p : @math3d.Vec3,
  c : @math3d.Vec3,
  x : Double,
  y : Double,
) -> Unit {
  @mesh3d.push_vertex(self.vertices, p.x, p.y, p.z, c.x, c.y, c.z, x, y)
}

///|
/// Independent quads and consecutive ribbon sections share the same winding.
fn Batch::join(self : Batch, both : Bool) -> Unit {
  let i = self.vertices.length() / @mesh3d.vertex3d_stride - 4
  self.indices.append([i, i + 1, i + 2, i + 1, i + 3, i + 2])
  if both {
    self.indices.append([i + 2, i + 1, i, i + 2, i + 3, i + 1])
  }
}

///|
/// Oriented sprite with two world-space half-axes. Drop whole primitives
/// if the vertex budget has been exhausted.
pub fn Batch::sprite(
  self : Batch,
  center : @math3d.Vec3,
  dx : @math3d.Vec3,
  dy : @math3d.Vec3,
  color : @math3d.Vec3,
) -> Unit {
  if self.vertices.length() / @mesh3d.vertex3d_stride + 4 > self.limit {
    return
  }
  fn corner(x : Double, y : Double) -> Unit {
    @mesh3d.push_vertex(
      self.vertices,
      center.x + dx.x * x + dy.x * y,
      center.y + dx.y * x + dy.y * y,
      center.z + dx.z * x + dy.z * y,
      color.x,
      color.y,
      color.z,
      x,
      y,
    )
  }
  corner(-1, -1)
  corner(1, -1)
  corner(-1, 1)
  corner(1, 1)
  self.join(self.double_sided)
}

///|
pub fn Batch::glow(
  self : Batch,
  p : @math3d.Vec3,
  size : Double,
  color : @math3d.Vec3,
) -> Unit {
  self.sprite(p, self.right.scale(size), self.up.scale(size), color)
}

///|
pub fn Batch::streak(
  self : Batch,
  p : @math3d.Vec3,
  direction : @math3d.Vec3,
  width : Double,
  color : @math3d.Vec3,
) -> Unit {
  let side = self.right
    .scale(-direction.dot(self.up))
    .add(self.up.scale(direction.dot(self.right)))
  if side.dot(side) < 0.000001 {
    return
  }
  self.sprite(p, direction, side.normalize().scale(width), color)
}

///|
/// One cross-section of a strip. The edges can follow independent paths.
pub(all) struct RibbonSection {
  a : @math3d.Vec3
  b : @math3d.Vec3
  intensity : Double
}

///|
/// Sample both endpoints and all subdivisions. Each ribbon is double-sided
/// and starts a fresh strip, even when other primitives share this batch.
pub fn Batch::ribbon(
  self : Batch,
  segments : Int32,
  color : @math3d.Vec3,
  sample : (Double) -> RibbonSection,
) -> Unit {
  let free = self.limit - self.vertices.length() / @mesh3d.vertex3d_stride
  if segments < 1 || segments > free / 2 - 1 {
    return
  }
  for i in 0..<=segments {
    let section = sample(i.to_double() / segments.to_double())
    let y = 2.0 + section.intensity.max(0.0)
    self.vertex(section.a, color, 0, y)
    self.vertex(section.b, color, 1, y)
    if i > 0 {
      self.join(true)
    }
  }
}

///|
/// Empty batches emit no command. A custom shader can override the default
/// falloff while preserving the draw3d particle vertex and uniform layout.
/// Turn depth writes off for `shader` with `set_shader_raster_state`; otherwise
/// a glow hides the glows and trails drawn behind it.
pub fn Batch::append_draw_command(
  self : Batch,
  commands : Array[@gfx.DrawTrianglesCommand],
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  width : Int32,
  height : Int32,
  vp : @math3d.Mat4,
  pipeline_id~ : Int32 = 0,
  uniform_hash~ : Int32 = 0,
) -> Unit {
  if self.indices.is_empty() {
    return
  }
  commands.push(
    @draw3d.new_particle_draw_command(
      dst,
      shader,
      @gfx.new_dst_region(0, 0, width, height, self.indices.length()),
      0,
      pipeline_id,
      uniform_hash,
      @gfx.BlendMode::from_int(2),
      self.vertices,
      self.indices,
      vp,
      [],
    ),
  )
}
