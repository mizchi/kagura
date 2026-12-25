///|
/// Convert a Grid2D to a 3D mesh for visualization.
/// Each walkable tile becomes a floor quad, each wall becomes a raised block.
pub fn grid_to_mesh3d(
  grid : @terrain.Grid2D,
  tile_size~ : Double = 1.0,
  wall_height~ : Double = 1.0,
) -> @mesh3d.Mesh3D {
  let vdata : Array[Double] = []
  let indices : Array[Int32] = []
  let mut vi = 0
  for y in 0..<grid.height {
    for x in 0..<grid.width {
      let tile = grid.get(x, y)
      let fx = x.to_double() * tile_size
      let fz = y.to_double() * tile_size
      match tile {
        Wall =>
          vi = add_box(
            vdata, indices, vi, fx, 0.0, fz, tile_size, wall_height, tile_size,
          )
        Door => {
          // Half-height block
          let h = wall_height * 0.5
          vi = add_box(vdata, indices, vi, fx, 0.0, fz, tile_size, h, tile_size)
        }
        Water =>
          // Low floor
          vi = add_floor_quad(vdata, indices, vi, fx, -0.1, fz, tile_size)
        Empty => ()
        _ =>
          // Floor/Corridor/Start/Goal/etc: floor quad at y=0
          vi = add_floor_quad(vdata, indices, vi, fx, 0.0, fz, tile_size)
      }
    }
  }
  @mesh3d.Mesh3D::new(vdata, indices)
}

///|
/// Four corners of a face, counter-clockwise as seen from the side its normal
/// points to. Renderers do not draw the other side.
fn add_face(
  vdata : Array[Double],
  indices : Array[Int32],
  vi : Int32,
  corners : FixedArray[(Double, Double, Double)],
  normal : (Double, Double, Double),
) -> Int32 {
  let (nx, ny, nz) = normal
  let uvs : FixedArray[(Double, Double)] = [
    (0.0, 1.0),
    (1.0, 1.0),
    (1.0, 0.0),
    (0.0, 0.0),
  ]
  for i, corner in corners {
    let (x, y, z) = corner
    let (u, v) = uvs[i]
    @mesh3d.push_vertex(vdata, x, y, z, nx, ny, nz, u, v)
  }
  @mesh3d.push_quad(indices, vi)
  vi + corners.length()
}

///|
/// Add a floor quad (2 triangles) at the given position facing up (+Y).
fn add_floor_quad(
  vdata : Array[Double],
  indices : Array[Int32],
  vi : Int32,
  x : Double,
  y : Double,
  z : Double,
  size : Double,
) -> Int32 {
  let x1 = x + size
  let z1 = z + size
  add_face(
    vdata,
    indices,
    vi,
    [(x, y, z1), (x1, y, z1), (x1, y, z), (x, y, z)],
    (0.0, 1.0, 0.0),
  )
}

///|
/// Add a box (6 faces, 24 vertices) at the given position.
fn add_box(
  vdata : Array[Double],
  indices : Array[Int32],
  vi : Int32,
  x : Double,
  y : Double,
  z : Double,
  sx : Double,
  sy : Double,
  sz : Double,
) -> Int32 {
  let x1 = x + sx
  let y1 = y + sy
  let z1 = z + sz
  let faces : FixedArray[
    (FixedArray[(Double, Double, Double)], (Double, Double, Double)),
  ] = [
    // Top
    ([(x, y1, z1), (x1, y1, z1), (x1, y1, z), (x, y1, z)], (0.0, 1.0, 0.0)),
    // Bottom
    ([(x, y, z), (x1, y, z), (x1, y, z1), (x, y, z1)], (0.0, -1.0, 0.0)),
    // Front
    ([(x, y, z1), (x1, y, z1), (x1, y1, z1), (x, y1, z1)], (0.0, 0.0, 1.0)),
    // Back
    ([(x1, y, z), (x, y, z), (x, y1, z), (x1, y1, z)], (0.0, 0.0, -1.0)),
    // Right
    ([(x1, y, z1), (x1, y, z), (x1, y1, z), (x1, y1, z1)], (1.0, 0.0, 0.0)),
    // Left
    ([(x, y, z), (x, y, z1), (x, y1, z1), (x, y1, z)], (-1.0, 0.0, 0.0)),
  ]
  let mut next = vi
  for face in faces {
    let (corners, normal) = face
    next = add_face(vdata, indices, next, corners, normal)
  }
  next
}
