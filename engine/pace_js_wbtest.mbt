///|
extern "js" fn devtools(pause : Bool, steps : Int32) -> Unit =
  #| (pause, steps) => {
  #|   globalThis.kaguraDevtools.pause(pause);
  #|   if (steps > 0) globalThis.kaguraDevtools.step(steps);
  #| }

///|
/// A session on a display whose clock the test sets.
priv struct Display {
  session : RunSession
  mut now : Double
  mut loading : Bool
  /// What the loop did since the last look.
  mut updates : Int32
  mut draws : Int32
  /// The turn of the wheel since the last update, and what the updates were told.
  mut wheel : Double
  mut turned : Double
}

///|
fn Display::new(updates_per_second? : Int32) -> Display {
  let mut display : Display? = None
  let session = RunSession::new(clock=() => {
    display.map_or(0.0, display => display.now)
  })
  let screen : Display = {
    session,
    now: 0.0,
    loading: false,
    updates: 0,
    draws: 0,
    wheel: 0.0,
    turned: 0.0,
  }
  display = Some(screen)
  @platform.set_web_canvas_hooks(
    @platform.new_web_canvas_hooks(
      (_, _) => true,
      _ => (),
      () => false,
      (_, _) => @core.new_outside_size(32.0, 24.0),
      (_, _) => @gfx.create_offscreen_surface_token(32, 24),
      (_, _) => {
        // The page forgets the wheel once it has told about it.
        let wheel = screen.wheel
        screen.wheel = 0.0
        @core.new_input_snapshot(0.0, 0.0, 0.0, wheel, [])
      },
      (_, _, _) => false,
      (_, _, _) => false,
      (_, _, mode) => mode,
      (_, _, mode) => mode,
      (_, _, scale) => scale,
      (_, _, scale) => scale,
      (_, _, on) => on,
      (_, _, on) => on,
      (_, _) => (),
      (_, _) => (),
      (_, _, _) => (),
      (_, _) => false,
      (_, _, _) => 0,
      (_, _, _) => 0,
    ),
  )
  configure_session(
    session,
    @platform.create_web_canvas_platform("#fake"),
    StartupGraphics::{ fail: "", stages: [], },
    {
      dst: @gfx.new_image_handle(42, 32, 24),
      shader: @gfx.new_shader_handle(43, ""),
      screen_w: 32,
      screen_h: 24,
    },
    () => if screen.loading { Pending } else { Ready },
    input => {
      screen.updates += 1
      screen.turned += input.wheel_y
    },
    _ => {
      screen.draws += 1
      []
    },
    None,
    None,
    None,
    735,
    updates_per_second,
  )
  screen
}

///|
/// Show frames for this long, and tell how many updates and pictures there were.
fn Display::show(
  self : Display,
  hz : Double,
  seconds : Double,
) -> (Int32, Int32) {
  self.updates = 0
  self.draws = 0
  for _ in 0..<(hz * seconds).round().to_int() {
    self.session.step()
    self.now += 1000.0 / hz
  }
  (self.updates, self.draws)
}

///|
test "a game with `updates_per_second` is as fast on every display" {
  for hz in [30.0, 60.0, 144.0] {
    let display = Display::new(updates_per_second=60)
    let (updates, draws) = display.show(hz, 2.0)
    assert_true((updates - 120).abs() <= 1, msg="\{hz} Hz: \{updates}")
    assert_eq(draws, (hz * 2.0).to_int())
    display.session.stop()
  }
  // Without it, every frame has its update.
  let display = Display::new()
  assert_eq(display.show(144.0, 2.0), (288, 288))
  display.session.stop()
  @platform.reset_web_canvas_hooks()
}

///|
test "the first frame shows the first update, and no turn of the wheel is lost" {
  let display = Display::new(updates_per_second=60)
  assert_eq(display.show(240.0, 1.0 / 240.0), (1, 1))
  for _ in 0..<40 {
    display.wheel += 1.0
    display.show(240.0, 1.0 / 240.0) |> ignore
  }
  assert_eq(display.turned + display.wheel, 40.0)
  display.session.stop()
  @platform.reset_web_canvas_hooks()
}

///|
test "input from before the game was ready does not reach it" {
  let display = Display::new(updates_per_second=60)
  display.loading = true
  display.wheel = 3.0
  assert_eq(display.show(60.0, 0.1), (0, 0))
  display.loading = false
  assert_eq(display.show(60.0, 0.1), (6, 6))
  assert_eq(display.turned, 0.0)
  display.session.stop()
  @platform.reset_web_canvas_hooks()
}

///|
test "devtools stop the game and step it once per frame, whatever the clock says" {
  let display = Display::new(updates_per_second=60)
  display.show(120.0, 1.0) |> ignore
  devtools(true, 0)
  assert_eq(display.show(120.0, 5.0), (0, 600))
  devtools(true, 5)
  assert_eq(display.show(120.0, 1.0), (5, 120))
  // The time that it stood still is not caught up with.
  devtools(false, 0)
  assert_eq(display.show(120.0, 1.0), (60, 120))
  display.session.stop()
  @platform.reset_web_canvas_hooks()
}

///|
test "a rate of no updates is refused" {
  let errors : Array[RunFailure] = []
  let session = RunSession::new(on_error=error => errors.push(error))
  configure_session(
    session,
    @platform.create_web_canvas_platform("#fake"),
    StartupGraphics::{ fail: "", stages: [], },
    {
      dst: @gfx.new_image_handle(42, 32, 24),
      shader: @gfx.new_shader_handle(43, ""),
      screen_w: 32,
      screen_h: 24,
    },
    () => Ready,
    _ => (),
    _ => [],
    None,
    None,
    None,
    735,
    Some(0),
  )
  assert_eq(errors.length(), 1)
  assert_eq(errors[0].stage, Options)
}
