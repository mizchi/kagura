///|
pub type Particle = @particles.Particle

///|
pub type EmitterConfig = @particles.EmitterConfig

///|
pub type ParticleEmitter = @particles.ParticleEmitter

///|
pub fn default_emitter_config() -> EmitterConfig {
  @particles.default_emitter_config()
}

///|
/// Build billboard vertices for all active particles.
/// Returns (vertex_data, indices) in stride-8 format.
/// Normal channels encode RGB color, uv.x encodes alpha.
pub fn build_billboard_vertices(
  emitter : ParticleEmitter,
  camera_right : @math3d.Vec3,
  camera_up : @math3d.Vec3,
) -> (Array[Double], Array[Int32]) {
  let vertices : Array[Double] = []
  let indices : Array[Int32] = []
  fill_billboard_vertices(emitter, camera_right, camera_up, vertices, indices)
  (vertices, indices)
}

///|
/// Replace both arrays with the current billboard mesh. Reuse the arrays
/// only after the consumer has finished with the previous frame's commands.
pub fn fill_billboard_vertices(
  emitter : ParticleEmitter,
  camera_right : @math3d.Vec3,
  camera_up : @math3d.Vec3,
  vertices : Array[Double],
  indices : Array[Int32],
) -> Unit {
  let n = emitter.particle_count()
  vertices.resize(n * 4 * @mesh3d.vertex3d_stride, 0.0)
  indices.resize(n * 6, 0)
  write_billboard_vertices(
    emitter, camera_right, camera_up, vertices, indices, 0,
  )
}

///|
fn write_billboard_vertices(
  emitter : ParticleEmitter,
  camera_right : @math3d.Vec3,
  camera_up : @math3d.Vec3,
  vertex_data : Array[Double],
  indices : Array[Int32],
  first_particle : Int32,
) -> Unit {
  let cs = emitter.config.color_start
  let ce = emitter.config.color_end
  let base_vertex = first_particle * 4
  let vertex_start = base_vertex * @mesh3d.vertex3d_stride
  let index_start = first_particle * 6
  let n = emitter.particle_count()
  for i in 0..<n {
    let p = emitter.particles[i]
    let t = if p.max_age > 0.0 { p.age / p.max_age } else { 1.0 }
    // Interpolate color
    let r = cs.x + (ce.x - cs.x) * t
    let g = cs.y + (ce.y - cs.y) * t
    let b = cs.z + (ce.z - cs.z) * t
    let a = cs.w + (ce.w - cs.w) * t
    let half = p.size * 0.5
    let rx = camera_right.x * half
    let ry = camera_right.y * half
    let rz = camera_right.z * half
    let ux = camera_up.x * half
    let uy = camera_up.y * half
    let uz = camera_up.z * half
    let left_x = p.position.x - rx
    let left_y = p.position.y - ry
    let left_z = p.position.z - rz
    let right_x = p.position.x + rx
    let right_y = p.position.y + ry
    let right_z = p.position.z + rz
    // Preserve the CPU builder's arithmetic order, winding, and color layout.
    let v = vertex_start + i * 4 * @mesh3d.vertex3d_stride
    write_billboard_corner(
      vertex_data,
      v,
      left_x - ux,
      left_y - uy,
      left_z - uz,
      r,
      g,
      b,
      a,
    )
    write_billboard_corner(
      vertex_data,
      v + 8,
      right_x - ux,
      right_y - uy,
      right_z - uz,
      r,
      g,
      b,
      a,
    )
    write_billboard_corner(
      vertex_data,
      v + 16,
      right_x + ux,
      right_y + uy,
      right_z + uz,
      r,
      g,
      b,
      a,
    )
    write_billboard_corner(
      vertex_data,
      v + 24,
      left_x + ux,
      left_y + uy,
      left_z + uz,
      r,
      g,
      b,
      a,
    )
    let base = base_vertex + i * 4
    let idx = index_start + i * 6
    indices[idx] = base
    indices[idx + 1] = base + 1
    indices[idx + 2] = base + 2
    indices[idx + 3] = base
    indices[idx + 4] = base + 2
    indices[idx + 5] = base + 3
  }
}

///|
fn write_billboard_corner(
  data : Array[Double],
  offset : Int32,
  x : Double,
  y : Double,
  z : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  data[offset] = x
  data[offset + 1] = y
  data[offset + 2] = z
  data[offset + 3] = r
  data[offset + 4] = g
  data[offset + 5] = b
  data[offset + 6] = a
  data[offset + 7] = 0
}
