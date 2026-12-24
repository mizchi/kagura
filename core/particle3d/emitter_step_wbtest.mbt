///|
/// The motion written with vector operations, to compare every bit.
fn reference_step(
  particles : Array[(@math3d.Vec3, @math3d.Vec3, Double, Double)],
  gravity : @math3d.Vec3,
  dt : Double,
) -> Unit {
  let mut i = 0
  while i < particles.length() {
    let (position, velocity, age, max_age) = particles[i]
    let age = age + dt
    if age >= max_age {
      let last = particles.unsafe_pop()
      if i < particles.length() {
        particles[i] = last
      }
    } else {
      let velocity = velocity.add(gravity.scale(dt))
      particles[i] = (position.add(velocity.scale(dt)), velocity, age, max_age)
      i += 1
    }
  }
}

///|
test "particles move and expire exactly as the vector form" {
  let config = {
    ..default_emitter_config(),
    spawn_rate: 200.0,
    gravity: @math3d.Vec3::new(0.3, -9.8, 0.7),
    max_particles: 200,
  }
  let emitter = ParticleEmitter::new(config)
  emitter.update(1.0)
  let expected = emitter.particles.map(p => {
    (p.position, p.velocity, p.age, p.max_age)
  })
  assert_eq(expected.length(), 200)
  let dt = 1.0 / 60.0
  for _ in 0..<90 {
    emitter.update_physics_only(dt)
    reference_step(expected, config.gravity, dt)
  }
  assert_true(expected.length() > 0 && expected.length() < 200)
  assert_eq(
    emitter.particles.map(p => (p.position.x, p.position.y, p.position.z)),
    expected.map(e => (e.0.x, e.0.y, e.0.z)),
  )
  assert_eq(
    emitter.particles.map(p => (p.velocity.x, p.velocity.y, p.velocity.z)),
    expected.map(e => (e.1.x, e.1.y, e.1.z)),
  )
}
