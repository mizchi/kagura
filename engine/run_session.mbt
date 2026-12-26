///|
fn[P : @platform.PlatformDriver, G : @gfx.GraphicsDriver] initialize_session(
  session : RunSession,
  platform : P,
  get_surface : () -> @gfx.SurfaceToken raise,
  create_graphics : (@gfx.SurfaceToken) -> G,
  width : Int32,
  height : Int32,
  title : String,
) -> (G, EngineContext)? {
  let mut stage = Options
  try {
    if width <= 0 || height <= 0 {
      session.fail(stage, "Viewport dimensions must be positive")
      return None
    }
    stage = Platform
    platform.initialize(
      @platform.new_window_options(title, width, height, false, true),
    )
    stage = Surface
    let surface = get_surface()
    let graphics = create_graphics(surface)
    stage = Graphics
    graphics.initialize()
    stage = Image
    let dst = graphics.new_image(width, height)
    stage = Shader
    let shader = graphics.new_shader(@gfx.default_builtin_shader_source())
    Some((graphics, { dst, shader, screen_w: width, screen_h: height, }))
  } catch {
    error => {
      session.fail(stage, error.to_string())
      None
    }
  }
}

///|
fn[P : @platform.PlatformDriver, G : @gfx.GraphicsDriver] configure_session(
  session : RunSession,
  platform : P,
  graphics : G,
  ctx : EngineContext,
  readiness : () -> StartupReadiness,
  update : (@core.InputSnapshot) -> Unit,
  draw : (EngineContext) -> Array[@gfx.DrawTrianglesCommand],
  on_frame : (() -> Unit)?,
  after_render : ((Double, Double) -> Unit)?,
  audio_ctx : @audio.MixerAudioContext?,
  audio_frames_per_tick : Int32,
  updates_per_second : Int32?,
) -> Unit {
  if audio_frames_per_tick <= 0 {
    session.fail(Audio, "audio_frames_per_tick must be positive")
    return
  }
  if updates_per_second is Some(rate) && rate <= 0 {
    session.fail(Options, "updates_per_second must be positive")
    return
  }
  // After a long wait at most a tenth of a second is caught up with.
  let pace = updates_per_second.map(rate => {
    @core.new_fixed_step_config(rate, (rate / 10).max(1))
  })
  let paced = Ref(@core.initial_fixed_step_state())
  let updated = Ref(session.now_ms())
  let tick = Ref(0)
  let audio_tick_ms = audio_frames_per_tick.to_double() / 44100.0 * 1000.0
  let accumulated = Ref(0.0)
  let previous = Ref(session.now_ms())
  let host = @services.capture_frame_host()
  let control = @devtools.RunControl::new()
  session.own(control.register())
  session.set_frame(fn() {
    let mut stage = Graphics
    try {
      match readiness() {
        Pending => return
        Unavailable(message) => {
          session.fail(Graphics, message)
          return
        }
        Ready =>
          if session.state is Starting {
            session.ready()
            // What was pressed while the game was loading is not meant for it.
            let _ = platform.capture_input(tick.val)
            previous.val = session.now_ms()
            // The first frame shows the first update.
            if updates_per_second is Some(rate) {
              updated.val = previous.val - 1000.0 / rate.to_double()
            }
            stage = Audio
            match audio_ctx {
              Some(_) =>
                if @audio.audio_try_initialize(@audio.default_audio_format()) {
                  session.own(fn() { @audio.audio_close() })
                }
              None => ()
            }
          }
      }
      stage = Input
      if platform.should_close() {
        session.stop()
        return
      }
      platform.poll_events()
      stage = Resize
      let outside = platform.outside_size()
      let width = outside.width.to_int()
      let height = outside.height.to_int()
      if width > 0 &&
        height > 0 &&
        (width != ctx.screen_w || height != ctx.screen_h) {
        graphics.resize(width, height)
        let image = graphics.new_image(width, height)
        ctx.dst = image
        ctx.screen_w = width
        ctx.screen_h = height
      }
      stage = Update
      let update_start = session.now_ms()
      let turns = match pace {
        // Devtools step one update per displayed frame, whatever the clock says.
        Some(config) if !control.paused => {
          let elapsed = update_start - updated.val
          let step = @core.pace_updates(paced.val, elapsed, config)
          paced.val = step.next_state
          step.updates
        }
        _ => 1
      }
      updated.val = update_start
      let mut advance = true
      // A frame without an update leaves the input alone: a turn of the wheel or a
      // short press would be lost.
      for _ in 0..<turns {
        // Devtools pause here, so every game can be frozen and stepped while the
        // frame keeps being drawn. Audio waits with the simulation.
        advance = control.begin_update()
        // Read input even when paused: edges and wheel deltas made meanwhile must
        // not arrive all at once on resume.
        let input = platform.capture_input(tick.val)
        if advance {
          tick.val += 1
          update(input)
          if !session.is_active() {
            return
          }
          match on_frame {
            Some(callback) => callback()
            None => ()
          }
        }
      }
      if !session.is_active() {
        return
      }
      stage = Draw
      let draw_start = session.now_ms()
      let commands = draw(ctx)
      if !session.is_active() {
        return
      }
      let draw_end = session.now_ms()
      stage = Render
      render_commands(graphics, commands)
      let render_end = session.now_ms()
      match host {
        Some(host) =>
          (host.publish_phases)(
            draw_start - update_start,
            draw_end - draw_start,
            render_end - draw_end,
          )
        None => ()
      }
      match after_render {
        Some(callback) => callback(draw_end - draw_start, render_end - draw_end)
        None => ()
      }
      if !session.is_active() {
        return
      }
      stage = Audio
      let now = session.now_ms()
      let elapsed = (now - previous.val).max(0.0)
      previous.val = now
      match audio_ctx {
        Some(audio) if advance => {
          @audio.audio_resume()
          accumulated.val += elapsed
          while accumulated.val >= audio_tick_ms {
            let _ = @audio.audio_render_and_write(audio, audio_frames_per_tick)
            audio.tick_bgm(audio_frames_per_tick)
            accumulated.val -= audio_tick_ms
          }
        }
        _ => ()
      }
    } catch {
      error => session.fail(stage, error.to_string())
    }
  })
}
