///|
test "ParticleEmitter::build_billboard_vertices generates correct geometry" {
  let config = {
    ..default_emitter_config(),
    spawn_rate: 1000.0,
    max_particles: 256,
  }
  let emitter = ParticleEmitter::new(config)
  emitter.update(0.01) // Spawn some particles
  let count = emitter.particle_count()
  assert_true(count > 0)
  let right = @math3d.Vec3::unit_x()
  let up = @math3d.Vec3::unit_y()
  let (vertex_data, indices) = build_billboard_vertices(emitter, right, up)
  // 4 vertices per particle, 8 doubles per vertex
  assert_eq(vertex_data.length(), count * 4 * @mesh3d.vertex3d_stride)
  // 6 indices per particle (2 triangles)
  assert_eq(indices.length(), count * 6)
}

///|
test "build_billboard_vertices encodes color in normal channels" {
  let config = {
    ..default_emitter_config(),
    spawn_rate: 1000.0,
    color_start: @math3d.Vec4::new(1.0, 0.5, 0.25, 0.8),
    color_end: @math3d.Vec4::new(1.0, 0.5, 0.25, 0.8),
    max_particles: 256,
  }
  let emitter = ParticleEmitter::new(config)
  emitter.update(0.01)
  assert_true(emitter.particle_count() > 0)
  let right = @math3d.Vec3::unit_x()
  let up = @math3d.Vec3::unit_y()
  let (vd, _) = build_billboard_vertices(emitter, right, up)
  // First vertex: offset 3,4,5 = normal (RGB), offset 6 = uv.x (alpha)
  let r = vd[3]
  let g = vd[4]
  let b = vd[5]
  let a = vd[6]
  // At age=0, t=0, so color = color_start
  assert_true((r - 1.0).abs() < 0.01)
  assert_true((g - 0.5).abs() < 0.01)
  assert_true((b - 0.25).abs() < 0.01)
  assert_true((a - 0.8).abs() < 0.01)
}

///|
test "billboard batch preserves an offset, corner order, and interpolated color" {
  let emitter = ParticleEmitter::new({
    ..default_emitter_config(),
    spawn_rate: 1.0,
    max_particles: 1,
    size_min: 0.5,
    size_max: 0.5,
    lifetime_min: 2,
    lifetime_max: 2,
    position: @math3d.Vec3::new(-4, 5, 6),
    color_start: @math3d.Vec4::new(1, 0, 0.25, 1),
    color_end: @math3d.Vec4::new(0, 1, 0.75, 0),
  })
  emitter.update(1.0)
  emitter.particles[0].age = 1.0
  let vertices = Array::make(64, -99.0)
  let indices = Array::make(12, -1)
  let right = @math3d.Vec3::new(0.6, 0, 0.8)
  let up = @math3d.Vec3::new(-0.8, 0, 0.6)
  write_billboard_vertices(emitter, right, up, vertices, indices, 1)
  let p = emitter.particles[0].position
  let r = right.scale(0.25)
  let u = up.scale(0.25)
  assert_eq(vertices[:32].to_array(), Array::make(32, -99.0))
  for
    i, corner in [
      p.sub(r).sub(u),
      p.add(r).sub(u),
      p.add(r).add(u),
      p.sub(r).add(u),
    ] {
    let start = 32 + i * 8
    assert_eq(vertices[start:start + 8].to_array(), [
      corner.x,
      corner.y,
      corner.z,
      0.5,
      0.5,
      0.5,
      0.5,
      0,
    ])
  }
  assert_eq(indices, [-1, -1, -1, -1, -1, -1, 4, 5, 6, 4, 6, 7])
}

///|
test "reusing billboard buffers truncates stale geometry and preserves owned frames" {
  let emitter = ParticleEmitter::new({
    ..default_emitter_config(),
    spawn_rate: 5,
    max_particles: 5,
  })
  let right = @math3d.Vec3::unit_x()
  let up = @math3d.Vec3::unit_y()
  let vertices : Array[Double] = []
  let indices : Array[Int32] = []
  for n in [5, 2, 0, 3] {
    emitter.particles.clear()
    emitter.update(n.to_double() / 5.0)
    fill_billboard_vertices(emitter, right, up, vertices, indices)
    let (owned_vertices, owned_indices) = build_billboard_vertices(
      emitter, right, up,
    )
    assert_eq(vertices, owned_vertices)
    assert_eq(indices, owned_indices)
    assert_eq(vertices.length(), n * 32)
    assert_eq(indices.length(), n * 6)
    if n > 0 {
      indices[0] = -7
      assert_eq(owned_indices[0], 0)
    }
  }
}
