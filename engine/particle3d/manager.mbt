///|
/// Burst-style particle manager.
///
/// Manages multiple one-shot emitters that spawn particles once
/// and automatically clean up when all particles expire.

///|
pub(all) struct ParticleManager {
  mut emitters : Array[BurstEmitter]
  particle_shader : @gfx.ShaderHandle
  /// Uniform storage, one entry per draw. The next frame writes over it.
  instance_scratch : Array[Array[Int32]]
}

///|
pub(all) struct BurstEmitter {
  emitter : ParticleEmitter
  mut spawned : Bool
}

///|
pub fn ParticleManager::new(shader_id : Int32) -> ParticleManager {
  {
    emitters: [],
    particle_shader: @gfx.new_shader_handle(
      shader_id,
      @draw3d.shader3d_particle_instanced_wgsl(),
    ),
    instance_scratch: [],
  }
}

///|
/// Spawn a burst emitter with the given config.
/// Particles are created on the next update() call.
pub fn ParticleManager::spawn(
  self : ParticleManager,
  config : EmitterConfig,
) -> Unit {
  self.emitters.push({ emitter: ParticleEmitter::new(config), spawned: false, })
}

///|
/// Update all emitters. Burst emitters spawn on first update,
/// then only update physics. Dead emitters are removed.
pub fn ParticleManager::update(self : ParticleManager, dt : Double) -> Unit {
  for be in self.emitters {
    if !be.spawned {
      // First frame: trigger burst spawn via large dt
      be.emitter.update(1.0)
      be.spawned = true
    } else {
      // Subsequent frames: physics only, no new spawns
      be.emitter.update_physics_only(dt)
    }
  }
  self.emitters = self.emitters.filter(fn(be) {
    be.emitter.particle_count() > 0
  })
}

///|
/// Build draw commands for all active emitters.
/// Renders additive-blended billboard particles.
pub fn ParticleManager::draw(
  self : ParticleManager,
  dst : @gfx.ImageHandle,
  camera : @camera3d.Camera3D,
  screen_w : Int32,
  screen_h : Int32,
  frame_count : Int32,
) -> Array[@gfx.DrawTrianglesCommand] {
  let cmds : Array[@gfx.DrawTrianglesCommand] = []
  self.append_draw_commands(cmds, dst, camera, screen_w, screen_h, frame_count)
  cmds
}

///|
/// Append particle draw commands into an existing command buffer.
/// Submit them before the next call, which writes over their uniforms.
pub fn ParticleManager::append_draw_commands(
  self : ParticleManager,
  cmds : Array[@gfx.DrawTrianglesCommand],
  dst : @gfx.ImageHandle,
  camera : @camera3d.Camera3D,
  screen_w : Int32,
  screen_h : Int32,
  frame_count : Int32,
) -> Unit {
  let count = self.total_particle_count()
  let capacity = @draw3d.particle_max_instances()
  let draws = (count + capacity - 1) / capacity
  self.instance_scratch.truncate(draws)
  if count == 0 {
    return
  }
  let vp = camera.view_projection_matrix()
  let view = camera.view_matrix()
  let cam_right = @math3d.Vec3::new(
    view.elements[0],
    view.elements[4],
    view.elements[8],
  )
  let cam_up = @math3d.Vec3::new(
    view.elements[1],
    view.elements[5],
    view.elements[9],
  )
  while self.instance_scratch.length() < draws {
    self.instance_scratch.push(@draw3d.new_particle_instance_dwords())
  }
  let mut first = 0
  for be in self.emitters {
    write_billboard_instances(be.emitter, self.instance_scratch, first)
    first += be.emitter.particle_count()
  }
  for i, dwords in self.instance_scratch {
    @draw3d.write_particle_view(dwords, vp, cam_right, cam_up)
    cmds.push(
      @draw3d.new_particle_instanced_draw_command(
        dst,
        self.particle_shader,
        screen_w,
        screen_h,
        frame_count,
        @gfx.BlendMode::from_int(2), // Additive blending
        dwords,
        (count - i * capacity).min(capacity),
      ),
    )
  }
}

///|
/// Write an emitter's particles from position `first`, across the draws.
fn write_billboard_instances(
  emitter : ParticleEmitter,
  draws : Array[Array[Int32]],
  first : Int32,
) -> Unit {
  let capacity = @draw3d.particle_max_instances()
  let cs = emitter.config.color_start
  let ce = emitter.config.color_end
  for i, p in emitter.particles {
    let at = first + i
    let t = if p.max_age > 0.0 { p.age / p.max_age } else { 1.0 }
    @draw3d.write_particle_instance(
      draws[at / capacity],
      at % capacity,
      p.position,
      p.size * 0.5,
      cs.x + (ce.x - cs.x) * t,
      cs.y + (ce.y - cs.y) * t,
      cs.z + (ce.z - cs.z) * t,
      cs.w + (ce.w - cs.w) * t,
    )
  }
}

///|
/// Get total active particle count across all emitters.
pub fn ParticleManager::total_particle_count(self : ParticleManager) -> Int32 {
  let mut total = 0
  for be in self.emitters {
    total = total + be.emitter.particle_count()
  }
  total
}
