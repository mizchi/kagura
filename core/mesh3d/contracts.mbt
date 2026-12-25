///|
/// 3D mesh data with configurable vertex layout.

///|
pub let vertex3d_stride : Int32 = 8

///|
#derive(Debug)
pub struct MeshBounds3D {
  min_x : Double
  min_y : Double
  min_z : Double
  max_x : Double
  max_y : Double
  max_z : Double
}

///|
pub impl Show for MeshBounds3D with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
#derive(Debug)
pub struct Mesh3D {
  vertex_data : Array[Double]
  indices : Array[Int32]
  bounds : MeshBounds3D
  format : VertexFormat
}

///|
pub impl Show for Mesh3D with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
/// Create a Mesh3D with standard_3d format (stride 8).
pub fn Mesh3D::new(
  vertex_data : Array[Double],
  indices : Array[Int32],
) -> Mesh3D {
  let format = VertexFormat::standard_3d()
  {
    vertex_data,
    indices,
    bounds: compute_mesh_bounds(vertex_data, format.stride()),
    format,
  }
}

///|
/// Create a Mesh3D with an explicit vertex format.
pub fn Mesh3D::new_with_format(
  vertex_data : Array[Double],
  indices : Array[Int32],
  format : VertexFormat,
) -> Mesh3D {
  {
    vertex_data,
    indices,
    bounds: compute_mesh_bounds(vertex_data, format.stride()),
    format,
  }
}

///|
pub fn Mesh3D::vertex_count(self : Mesh3D) -> Int32 {
  self.vertex_data.length() / self.format.stride()
}

///|
pub fn Mesh3D::triangle_count(self : Mesh3D) -> Int32 {
  self.indices.length() / 3
}

///|
pub fn Mesh3D::bounds(self : Mesh3D) -> MeshBounds3D {
  self.bounds
}

///|
fn compute_mesh_bounds(
  vertex_data : Array[Double],
  stride : Int32,
) -> MeshBounds3D {
  let vertex_count = vertex_data.length() / stride
  if vertex_count == 0 {
    return {
      min_x: 0.0,
      min_y: 0.0,
      min_z: 0.0,
      max_x: 0.0,
      max_y: 0.0,
      max_z: 0.0,
    }
  }
  let mut min_x = vertex_data[0]
  let mut min_y = vertex_data[1]
  let mut min_z = vertex_data[2]
  let mut max_x = min_x
  let mut max_y = min_y
  let mut max_z = min_z
  for i in 1..<vertex_count {
    let base = i * stride
    let x = vertex_data[base]
    let y = vertex_data[base + 1]
    let z = vertex_data[base + 2]
    if x < min_x {
      min_x = x
    }
    if y < min_y {
      min_y = y
    }
    if z < min_z {
      min_z = z
    }
    if x > max_x {
      max_x = x
    }
    if y > max_y {
      max_y = y
    }
    if z > max_z {
      max_z = z
    }
  }
  { min_x, min_y, min_z, max_x, max_y, max_z, }
}

///|
pub fn push_vertex(
  data : Array[Double],
  px : Double,
  py : Double,
  pz : Double,
  nx : Double,
  ny : Double,
  nz : Double,
  u : Double,
  v : Double,
) -> Unit {
  data.push(px)
  data.push(py)
  data.push(pz)
  data.push(nx)
  data.push(ny)
  data.push(nz)
  data.push(u)
  data.push(v)
}

///|
/// Unit cube centered at origin with side length `size`.
pub fn Mesh3D::cube(size : Double) -> Mesh3D {
  let h = size / 2.0
  let data : Array[Double] = []
  let indices : Array[Int32] = []
  let mut base = 0
  // +Z face (front)
  push_vertex(data, -h, -h, h, 0.0, 0.0, 1.0, 0.0, 1.0)
  push_vertex(data, h, -h, h, 0.0, 0.0, 1.0, 1.0, 1.0)
  push_vertex(data, h, h, h, 0.0, 0.0, 1.0, 1.0, 0.0)
  push_vertex(data, -h, h, h, 0.0, 0.0, 1.0, 0.0, 0.0)
  indices.push(base + 0)
  indices.push(base + 1)
  indices.push(base + 2)
  indices.push(base + 2)
  indices.push(base + 3)
  indices.push(base + 0)
  base = base + 4
  // -Z face (back)
  push_vertex(data, h, -h, -h, 0.0, 0.0, -1.0, 0.0, 1.0)
  push_vertex(data, -h, -h, -h, 0.0, 0.0, -1.0, 1.0, 1.0)
  push_vertex(data, -h, h, -h, 0.0, 0.0, -1.0, 1.0, 0.0)
  push_vertex(data, h, h, -h, 0.0, 0.0, -1.0, 0.0, 0.0)
  indices.push(base + 0)
  indices.push(base + 1)
  indices.push(base + 2)
  indices.push(base + 2)
  indices.push(base + 3)
  indices.push(base + 0)
  base = base + 4
  // +X face (right)
  push_vertex(data, h, -h, h, 1.0, 0.0, 0.0, 0.0, 1.0)
  push_vertex(data, h, -h, -h, 1.0, 0.0, 0.0, 1.0, 1.0)
  push_vertex(data, h, h, -h, 1.0, 0.0, 0.0, 1.0, 0.0)
  push_vertex(data, h, h, h, 1.0, 0.0, 0.0, 0.0, 0.0)
  indices.push(base + 0)
  indices.push(base + 1)
  indices.push(base + 2)
  indices.push(base + 2)
  indices.push(base + 3)
  indices.push(base + 0)
  base = base + 4
  // -X face (left)
  push_vertex(data, -h, -h, -h, -1.0, 0.0, 0.0, 0.0, 1.0)
  push_vertex(data, -h, -h, h, -1.0, 0.0, 0.0, 1.0, 1.0)
  push_vertex(data, -h, h, h, -1.0, 0.0, 0.0, 1.0, 0.0)
  push_vertex(data, -h, h, -h, -1.0, 0.0, 0.0, 0.0, 0.0)
  indices.push(base + 0)
  indices.push(base + 1)
  indices.push(base + 2)
  indices.push(base + 2)
  indices.push(base + 3)
  indices.push(base + 0)
  base = base + 4
  // +Y face (top)
  push_vertex(data, -h, h, h, 0.0, 1.0, 0.0, 0.0, 1.0)
  push_vertex(data, h, h, h, 0.0, 1.0, 0.0, 1.0, 1.0)
  push_vertex(data, h, h, -h, 0.0, 1.0, 0.0, 1.0, 0.0)
  push_vertex(data, -h, h, -h, 0.0, 1.0, 0.0, 0.0, 0.0)
  indices.push(base + 0)
  indices.push(base + 1)
  indices.push(base + 2)
  indices.push(base + 2)
  indices.push(base + 3)
  indices.push(base + 0)
  base = base + 4
  // -Y face (bottom)
  push_vertex(data, -h, -h, -h, 0.0, -1.0, 0.0, 0.0, 1.0)
  push_vertex(data, h, -h, -h, 0.0, -1.0, 0.0, 1.0, 1.0)
  push_vertex(data, h, -h, h, 0.0, -1.0, 0.0, 1.0, 0.0)
  push_vertex(data, -h, -h, h, 0.0, -1.0, 0.0, 0.0, 0.0)
  indices.push(base + 0)
  indices.push(base + 1)
  indices.push(base + 2)
  indices.push(base + 2)
  indices.push(base + 3)
  indices.push(base + 0)
  Mesh3D::new(data, indices)
}

///|
/// XZ plane centered at origin with given width and depth.
pub fn Mesh3D::plane(
  width : Double,
  depth : Double,
  subdivisions~ : Int32 = 4,
) -> Mesh3D {
  let hw = width / 2.0
  let hd = depth / 2.0
  let n = subdivisions
  let data : Array[Double] = []
  let indices : Array[Int32] = []
  // Generate (n+1)×(n+1) grid of vertices
  for row in 0..<=n {
    let t = row.to_double() / n.to_double()
    let z = -hd + t * depth
    let v = t
    for col in 0..<=n {
      let s = col.to_double() / n.to_double()
      let x = -hw + s * width
      let u = s
      push_vertex(data, x, 0.0, z, 0.0, 1.0, 0.0, u, v)
    }
  }
  // Generate triangles (CCW winding when viewed from above: +Y direction)
  let cols = n + 1
  for row in 0..<n {
    for col in 0..<n {
      let tl = row * cols + col
      let tr = tl + 1
      let bl = tl + cols
      let br = bl + 1
      // Triangle 1: tl, bl, tr (CCW from above)
      indices.push(tl)
      indices.push(bl)
      indices.push(tr)
      // Triangle 2: tr, bl, br (CCW from above)
      indices.push(tr)
      indices.push(bl)
      indices.push(br)
    }
  }
  Mesh3D::new(data, indices)
}

///|
/// UV sphere with given radius, number of horizontal segments, and vertical rings.
pub fn Mesh3D::sphere(
  radius : Double,
  segments : Int32,
  rings : Int32,
) -> Mesh3D {
  let data : Array[Double] = []
  let indices : Array[Int32] = []
  for ring in 0..<=rings {
    let phi = @math.PI * ring.to_double() / rings.to_double()
    let sin_phi = @math.sin(phi)
    let cos_phi = @math.cos(phi)
    for seg in 0..<=segments {
      let theta = 2.0 * @math.PI * seg.to_double() / segments.to_double()
      let sin_theta = @math.sin(theta)
      let cos_theta = @math.cos(theta)
      let nx = cos_theta * sin_phi
      let ny = cos_phi
      let nz = sin_theta * sin_phi
      let u = seg.to_double() / segments.to_double()
      let v = ring.to_double() / rings.to_double()
      push_vertex(data, radius * nx, radius * ny, radius * nz, nx, ny, nz, u, v)
    }
  }
  let cols = segments + 1
  for ring in 0..<rings {
    for seg in 0..<segments {
      let curr = ring * cols + seg
      let next = curr + cols
      // CCW when viewed from outside.
      indices.push(curr)
      indices.push(curr + 1)
      indices.push(next)
      indices.push(curr + 1)
      indices.push(next + 1)
      indices.push(next)
    }
  }
  Mesh3D::new(data, indices)
}

///|
/// Indices of the triangles whose front points away from their vertex normals.
/// Renderers do not draw back faces, so such a triangle is missing from the
/// picture. Triangles without area, such as those at the poles of a sphere, and
/// meshes without normals are left out.
pub fn Mesh3D::flipped_triangles(self : Mesh3D) -> Array[Int32] {
  let flipped : Array[Int32] = []
  if !self.format.has(Position3) || !self.format.has(Normal3) {
    return flipped
  }
  let stride = self.format.stride()
  let position = self.format.offset_of(Position3)
  let normal = self.format.offset_of(Normal3)
  let data = self.vertex_data
  for t in 0..<self.triangle_count() {
    let a = self.indices[t * 3] * stride
    let b = self.indices[t * 3 + 1] * stride
    let c = self.indices[t * 3 + 2] * stride
    let ux = data[b + position] - data[a + position]
    let uy = data[b + position + 1] - data[a + position + 1]
    let uz = data[b + position + 2] - data[a + position + 2]
    let vx = data[c + position] - data[a + position]
    let vy = data[c + position + 1] - data[a + position + 1]
    let vz = data[c + position + 2] - data[a + position + 2]
    let nx = uy * vz - uz * vy
    let ny = uz * vx - ux * vz
    let nz = ux * vy - uy * vx
    if nx * nx + ny * ny + nz * nz < 1.0e-12 {
      continue
    }
    let faces_away = [a, b, c]
      .iter()
      .any(corner => {
        nx * data[corner + normal] +
        ny * data[corner + normal + 1] +
        nz * data[corner + normal + 2] <=
        0.0
      })
    if faces_away {
      flipped.push(t)
    }
  }
  flipped
}

///|
/// Push two triangles (a quad) from 4 consecutive vertices starting at `base`.
/// Winding: base, base+1, base+2, base+2, base+3, base.
pub fn push_quad(indices : Array[Int32], base : Int32) -> Unit {
  indices.push(base)
  indices.push(base + 1)
  indices.push(base + 2)
  indices.push(base + 2)
  indices.push(base + 3)
  indices.push(base)
}

///|
/// Box mesh with given width (X), height (Y), depth (Z), bottom at y=0.
/// 5 faces (no bottom face): front, back, right, left, top.
pub fn Mesh3D::box(width : Double, height : Double, depth : Double) -> Mesh3D {
  let hw = width / 2.0
  let hd = depth / 2.0
  let data : Array[Double] = []
  let indices : Array[Int32] = []
  let mut base = 0
  // +Z face (front)
  push_vertex(data, -hw, 0.0, hd, 0.0, 0.0, 1.0, 0.0, 1.0)
  push_vertex(data, hw, 0.0, hd, 0.0, 0.0, 1.0, 1.0, 1.0)
  push_vertex(data, hw, height, hd, 0.0, 0.0, 1.0, 1.0, 0.0)
  push_vertex(data, -hw, height, hd, 0.0, 0.0, 1.0, 0.0, 0.0)
  push_quad(indices, base)
  base = base + 4
  // -Z face (back)
  push_vertex(data, hw, 0.0, -hd, 0.0, 0.0, -1.0, 0.0, 1.0)
  push_vertex(data, -hw, 0.0, -hd, 0.0, 0.0, -1.0, 1.0, 1.0)
  push_vertex(data, -hw, height, -hd, 0.0, 0.0, -1.0, 1.0, 0.0)
  push_vertex(data, hw, height, -hd, 0.0, 0.0, -1.0, 0.0, 0.0)
  push_quad(indices, base)
  base = base + 4
  // +X face (right)
  push_vertex(data, hw, 0.0, hd, 1.0, 0.0, 0.0, 0.0, 1.0)
  push_vertex(data, hw, 0.0, -hd, 1.0, 0.0, 0.0, 1.0, 1.0)
  push_vertex(data, hw, height, -hd, 1.0, 0.0, 0.0, 1.0, 0.0)
  push_vertex(data, hw, height, hd, 1.0, 0.0, 0.0, 0.0, 0.0)
  push_quad(indices, base)
  base = base + 4
  // -X face (left)
  push_vertex(data, -hw, 0.0, -hd, -1.0, 0.0, 0.0, 0.0, 1.0)
  push_vertex(data, -hw, 0.0, hd, -1.0, 0.0, 0.0, 1.0, 1.0)
  push_vertex(data, -hw, height, hd, -1.0, 0.0, 0.0, 1.0, 0.0)
  push_vertex(data, -hw, height, -hd, -1.0, 0.0, 0.0, 0.0, 0.0)
  push_quad(indices, base)
  base = base + 4
  // +Y face (top)
  push_vertex(data, -hw, height, hd, 0.0, 1.0, 0.0, 0.0, 1.0)
  push_vertex(data, hw, height, hd, 0.0, 1.0, 0.0, 1.0, 1.0)
  push_vertex(data, hw, height, -hd, 0.0, 1.0, 0.0, 1.0, 0.0)
  push_vertex(data, -hw, height, -hd, 0.0, 1.0, 0.0, 0.0, 0.0)
  push_quad(indices, base)
  ignore(base)
  Mesh3D::new(data, indices)
}

///|
pub extend MeshBounds3D with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MeshBounds3D with Show::{to_string, output}

///|
pub extend Mesh3D with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend Mesh3D with Show::{to_string, output}

///|
/// A cylinder along Y, centered on the origin. `top_radius` of 0 makes a cone.
pub fn Mesh3D::cylinder(
  radius : Double,
  height : Double,
  segments : Int32,
  top_radius? : Double,
) -> Mesh3D {
  let top_radius = top_radius.unwrap_or(radius)
  let data : Array[Double] = []
  let indices : Array[Int32] = []
  let half = height / 2.0
  // The side leans by this much when the ends differ.
  let slope = (radius - top_radius) / height
  let along = 1.0 / (1.0 + slope * slope).sqrt()
  for i in 0..<segments {
    for corner in [i, i + 1] {
      let u = corner.to_double() / segments.to_double()
      let angle = 2.0 * @math.PI * u
      let (x, z) = (@math.cos(angle), @math.sin(angle))
      let (nx, ny, nz) = (x * along, slope * along, z * along)
      push_vertex(data, x * radius, -half, z * radius, nx, ny, nz, u, 1.0)
      push_vertex(
        data,
        x * top_radius,
        half,
        z * top_radius,
        nx,
        ny,
        nz,
        u,
        0.0,
      )
    }
    let base = i * 4
    // CCW when viewed from outside.
    for index in [0, 1, 2, 1, 3, 2] {
      indices.push(base + index)
    }
  }
  for cap in [(-half, radius, -1.0), (half, top_radius, 1.0)] {
    let (y, reach, up) = cap
    if reach <= 0.0 {
      continue
    }
    let center = data.length() / 8
    push_vertex(data, 0.0, y, 0.0, 0.0, up, 0.0, 0.5, 0.5)
    for i in 0..<segments {
      let angle = 2.0 * @math.PI * i.to_double() / segments.to_double()
      let (x, z) = (@math.cos(angle), @math.sin(angle))
      push_vertex(
        data,
        x * reach,
        y,
        z * reach,
        0.0,
        up,
        0.0,
        0.5 + x * 0.5,
        0.5 + z * 0.5,
      )
    }
    for i in 0..<segments {
      let (a, b) = (center + 1 + i, center + 1 + (i + 1) % segments)
      indices.push(center)
      if up > 0.0 {
        indices.push(b)
        indices.push(a)
      } else {
        indices.push(a)
        indices.push(b)
      }
    }
  }
  Mesh3D::new(data, indices)
}
