///|
let screen_w : Int32 = 640

///|
let screen_h : Int32 = 480

///|
struct DemoState {
  mut camera : @camera3d.OrbitCamera
  emitters : Array[@particle3d.ParticleEmitter]
  meshes : Array[(Array[Double], Array[Int32])]
  particle_shader : @gfx.ShaderHandle
  mut time : Double
  mut prev_cursor_x : Double
  mut prev_cursor_y : Double
}

///|
fn DemoState::new() -> DemoState {
  let aspect = screen_w.to_double() / screen_h.to_double()
  let camera = @camera3d.OrbitCamera::new(
    @math3d.Vec3::new(0.0, 1.0, 0.0),
    6.0,
    0.0,
    0.3,
    @math.PI / 4.0,
    aspect,
    0.1,
    100.0,
  )
  // Create multiple emitters for stress test
  let emitters : Array[@particle3d.ParticleEmitter] = []
  let requested = stress_particle_count()
  let emitter_count = if requested > 0 { requested.min(8) } else { 50 }
  for i = 0; i < emitter_count; i = i + 1 {
    let angle = i.to_double() / emitter_count.to_double() * @math.PI * 2.0
    let radius = 2.0 + (i % 3).to_double()
    let x = @math.cos(angle) * radius
    let z = @math.sin(angle) * radius
    let cap = if requested > 0 {
      requested / emitter_count +
      (if i < requested % emitter_count { 1 } else { 0 })
    } else {
      2048
    }
    let config : @particle3d.EmitterConfig = {
      position: @math3d.Vec3::new(x, 0.0, z),
      spawn_rate: if requested > 0 {
        cap.to_double() * 60.0 + 1.0
      } else {
        500.0
      },
      initial_velocity_min: @math3d.Vec3::new(-0.5, 2.0, -0.5),
      initial_velocity_max: @math3d.Vec3::new(0.5, 5.0, 0.5),
      lifetime_min: 0.5,
      lifetime_max: 2.0,
      size_min: 0.03,
      size_max: 0.15,
      color_start: @math3d.Vec4::new(1.0, 0.9, 0.3, 1.0),
      color_end: @math3d.Vec4::new(1.0, 0.1, 0.0, 0.0),
      gravity: @math3d.Vec3::new(0.0, -3.0, 0.0),
      max_particles: cap,
    }
    let emitter = @particle3d.ParticleEmitter::new(config)
    if requested > 0 {
      // Fill to exactly the requested count, stagger the initial burst, and
      // replenish expired particles during the normal fixed-step simulation.
      emitter.update(1.0 / 60.0)
      for j, particle in emitter.particles {
        let age = (j.to_double() + 0.5) / cap.to_double() * particle.max_age
        particle.age = age
        particle.position = particle.position
          .add(particle.velocity.scale(age))
          .add(config.gravity.scale(0.5 * age * age))
        particle.velocity = particle.velocity.add(config.gravity.scale(age))
      }
    }
    emitters.push(emitter)
  }
  let particle_shader = @gfx.new_shader_handle(
    20,
    @draw3d.shader3d_particle_wgsl(),
  )
  {
    camera,
    meshes: Array::makei(emitter_count, _ => ([], [])),
    emitters,
    particle_shader,
    time: 0.0,
    prev_cursor_x: 0.0,
    prev_cursor_y: 0.0,
  }
}

///|
fn DemoState::update(self : DemoState, input : @core.InputSnapshot) -> Unit {
  let dt = 1.0 / 60.0
  self.time = self.time + dt
  // Camera orbit with left mouse drag
  let dx = input.cursor_x - self.prev_cursor_x
  let dy = input.cursor_y - self.prev_cursor_y
  self.prev_cursor_x = input.cursor_x
  self.prev_cursor_y = input.cursor_y
  let mut lmb = false
  for b in input.pressed_mouse_buttons {
    if b == 0 {
      lmb = true
      break
    }
  }
  if lmb {
    self.camera = self.camera.orbit(dx * -0.005, dy * -0.005)
  }
  if input.wheel_y != 0.0 {
    self.camera = self.camera.zoom(input.wheel_y * 0.05)
  }
  // Update all emitters
  for emitter in self.emitters {
    emitter.update(dt)
  }
}

///|
fn DemoState::draw(
  self : DemoState,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  let cam = @devtools3d.view_camera(self.camera.to_camera3d())
  let vp = cam.view_projection_matrix()
  let view = cam.view_matrix()
  // Extract camera right and up from view matrix for billboarding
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
  let commands : Array[@gfx.DrawTrianglesCommand] = []
  for i, emitter in self.emitters {
    let (vertex_data, indices) = self.meshes[i]
    @particle3d.fill_billboard_vertices(
      emitter, cam_right, cam_up, vertex_data, indices,
    )
    if indices.length() > 0 {
      let region = @gfx.new_dst_region(
        0,
        0,
        ctx.screen_w,
        ctx.screen_h,
        indices.length(),
      )
      let cmd = @draw3d.new_particle_draw_command(
        ctx.dst,
        self.particle_shader,
        region,
        0,
        200,
        self.time.to_int(),
        @gfx.BlendMode::from_int(2), // Add
        vertex_data,
        indices,
        vp,
        [],
      )
      commands.push(cmd)
    }
  }
  commands
}
