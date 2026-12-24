///|
/// 3D Particle System.
///
/// Billboard quad particles with emitter-based spawning.
/// Uses deterministic hash RNG for reproducible effects.

///|
pub(all) struct Particle {
  mut position : @math3d.Vec3
  mut velocity : @math3d.Vec3
  mut age : Double
  max_age : Double
  color : @math3d.Vec4
  mut size : Double
}

///|
pub(all) struct EmitterConfig {
  position : @math3d.Vec3
  spawn_rate : Double
  initial_velocity_min : @math3d.Vec3
  initial_velocity_max : @math3d.Vec3
  lifetime_min : Double
  lifetime_max : Double
  size_min : Double
  size_max : Double
  color_start : @math3d.Vec4
  color_end : @math3d.Vec4
  gravity : @math3d.Vec3
  max_particles : Int32
}

///|
pub fn default_emitter_config() -> EmitterConfig {
  {
    position: @math3d.Vec3::zero(),
    spawn_rate: 50.0,
    initial_velocity_min: @math3d.Vec3::new(-0.5, 1.0, -0.5),
    initial_velocity_max: @math3d.Vec3::new(0.5, 3.0, 0.5),
    lifetime_min: 0.5,
    lifetime_max: 2.0,
    size_min: 0.05,
    size_max: 0.15,
    color_start: @math3d.Vec4::new(1.0, 0.8, 0.2, 1.0),
    color_end: @math3d.Vec4::new(1.0, 0.2, 0.0, 0.0),
    gravity: @math3d.Vec3::new(0.0, -9.8, 0.0),
    max_particles: 256,
  }
}

///|
pub(all) struct ParticleEmitter {
  config : EmitterConfig
  mut particles : Array[Particle]
  mut spawn_accumulator : Double
  mut frame_count : Int32
}

///|
pub fn ParticleEmitter::new(config : EmitterConfig) -> ParticleEmitter {
  { config, particles: [], spawn_accumulator: 0.0, frame_count: 0, }
}

///|
/// Deterministic hash function for RNG.
fn hash_u32(seed : Int32) -> Int32 {
  let mut h = seed
  h = (h.reinterpret_as_uint() ^ (h.reinterpret_as_uint() >> 16)).reinterpret_as_int()
  h = h * 0x45d9f3b
  h = (h.reinterpret_as_uint() ^ (h.reinterpret_as_uint() >> 16)).reinterpret_as_int()
  h = h * 0x45d9f3b
  h = (h.reinterpret_as_uint() ^ (h.reinterpret_as_uint() >> 16)).reinterpret_as_int()
  h & 0x7FFFFFFF
}

///|
/// Convert hash to [0, 1] range.
fn hash_to_double(seed : Int32) -> Double {
  let h = hash_u32(seed)
  h.to_double() / 2147483647.0
}

///|
/// Linearly interpolate between min and max using a hash-based random value.
fn hash_lerp(seed : Int32, min : Double, max : Double) -> Double {
  min + hash_to_double(seed) * (max - min)
}

///|
/// Age and move every particle, and remove the expired ones by swapping in the
/// last. The scalars keep the order of `velocity += gravity * dt` and
/// `position += velocity * dt`, without the vectors in between.
fn ParticleEmitter::step(self : ParticleEmitter, dt : Double) -> Unit {
  let particles = self.particles
  let gx = self.config.gravity.x * dt
  let gy = self.config.gravity.y * dt
  let gz = self.config.gravity.z * dt
  let mut i = 0
  while i < particles.length() {
    let p = particles[i]
    p.age = p.age + dt
    if p.age >= p.max_age {
      let last = particles.unsafe_pop()
      // Don't increment i - re-check the swapped particle
      if i < particles.length() {
        particles[i] = last
      }
    } else {
      let vx = p.velocity.x + gx
      let vy = p.velocity.y + gy
      let vz = p.velocity.z + gz
      p.velocity = @math3d.Vec3::new(vx, vy, vz)
      p.position = @math3d.Vec3::new(
        p.position.x + vx * dt,
        p.position.y + vy * dt,
        p.position.z + vz * dt,
      )
      i = i + 1
    }
  }
}

///|
/// Update the emitter: age particles, remove dead ones, spawn new ones.
pub fn ParticleEmitter::update(self : ParticleEmitter, dt : Double) -> Unit {
  self.frame_count = self.frame_count + 1
  self.step(dt)
  // Spawn new particles
  self.spawn_accumulator = self.spawn_accumulator + self.config.spawn_rate * dt
  let to_spawn = self.spawn_accumulator.to_int()
  self.spawn_accumulator = self.spawn_accumulator - to_spawn.to_double()
  let available = self.config.max_particles - self.particles.length()
  let actual_spawn = if to_spawn < available { to_spawn } else { available }
  for j = 0; j < actual_spawn; j = j + 1 {
    let seed_base = self.frame_count * 1000 + j
    let vx = hash_lerp(
      seed_base,
      self.config.initial_velocity_min.x,
      self.config.initial_velocity_max.x,
    )
    let vy = hash_lerp(
      seed_base + 1,
      self.config.initial_velocity_min.y,
      self.config.initial_velocity_max.y,
    )
    let vz = hash_lerp(
      seed_base + 2,
      self.config.initial_velocity_min.z,
      self.config.initial_velocity_max.z,
    )
    let lifetime = hash_lerp(
      seed_base + 3,
      self.config.lifetime_min,
      self.config.lifetime_max,
    )
    let size = hash_lerp(
      seed_base + 4,
      self.config.size_min,
      self.config.size_max,
    )
    self.particles.push({
      position: self.config.position,
      velocity: @math3d.Vec3::new(vx, vy, vz),
      age: 0.0,
      max_age: lifetime,
      color: self.config.color_start,
      size,
    })
  }
}

///|
/// Update only physics and aging without spawning new particles.
/// Use this for burst emitters after the initial spawn.
pub fn ParticleEmitter::update_physics_only(
  self : ParticleEmitter,
  dt : Double,
) -> Unit {
  self.step(dt)
}

///|
/// Get the number of active particles.
pub fn ParticleEmitter::particle_count(self : ParticleEmitter) -> Int32 {
  self.particles.length()
}
