///|
/// A game made of a fixed 60 Hz step and a drawing.
///
/// `draw` must not change the game: the runner calls it whenever it needs to
/// know which buttons exist, not only when a frame is shown.
pub(open) trait Game {
  fn step(Self, Frame) -> Unit
  fn draw(Self, Canvas) -> Unit
  /// How panels and buttons look. Give every game its own.
  fn theme(Self) -> Theme = _
  /// JSON describing the state, for tools and browser tests.
  fn snapshot(Self) -> String = _
}

///|
/// A game that reports no state still plays; `kagura play` then shows only what
/// the screen says.
impl Game with fn snapshot(_) {
  "{}"
}

///|
impl Game with fn theme(_self) {
  standard
}

///|
let step_ms : Double = 1000.0 / 60.0

///|
/// Steps before a held key repeats, and between repeats.
let repeat_delay : Int32 = 16

///|
let repeat_interval : Int32 = 6

///|
priv struct Runner[G] {
  game : G
  title : String
  width : Double
  height : Double
  pointer : @ui.UIPointerInputAdapter
  held_steps : Map[Key, Int32]
  mut held : Array[Key]
  mut fresh : Array[Key]
  mut pressed : Bool
  mut released : Bool
  mut cancelled : Bool
  mut x : Double
  mut y : Double
  mut down : Bool
  mut focus : String
  mut tick : Int32
  mut previous_ms : Double
  mut owed_ms : Double
  /// The drawing for the current state, dropped by every step.
  mut canvas : Canvas?
  playtest : @playtest.Playtest
  /// What the script does next, after the pictures it asked for.
  mut waiting : @playtest.Input?
}

///|
fn[G] Runner::new(
  game : G,
  width : Int32,
  height : Int32,
  title~ : String = "",
) -> Runner[G] {
  {
    game,
    title,
    width: width.to_double(),
    height: height.to_double(),
    pointer: @ui.UIPointerInputAdapter::new(),
    held_steps: Map([]),
    held: [],
    fresh: [],
    pressed: false,
    released: false,
    cancelled: false,
    x: -1.0,
    y: -1.0,
    down: false,
    focus: "",
    tick: 0,
    previous_ms: -1.0,
    owed_ms: 0.0,
    canvas: None,
    playtest: @playtest.Playtest::new(width.to_double(), height.to_double()),
    waiting: None,
  }
}

///|
fn[G : Game] Runner::current(self : Runner[G]) -> Canvas {
  if self.canvas is Some(canvas) {
    return canvas
  }
  let canvas = Canvas::new(
    width=self.width,
    height=self.height,
    tick=self.tick,
    pointer=(self.x, self.y),
    down=self.down,
    focus=self.focus,
    theme=self.game.theme(),
  )
  self.game.draw(canvas)
  self.canvas = Some(canvas)
  canvas
}

///|
/// Fold one host sample into the pending input. A display faster than 60 Hz
/// samples more often than the game steps, so edges wait here for the next step.
fn[G] Runner::sample(
  self : Runner[G],
  input : @core.InputSnapshot,
  scale_x : Double,
  scale_y : Double,
) -> Unit {
  self.pointer.from_input_snapshot(input) |> ignore
  let pointer = self.pointer.pointer()
  if pointer.x != -1.0 || pointer.y != -1.0 {
    self.x = pointer.x * scale_x
    self.y = pointer.y * scale_y
  }
  self.down = pointer.down
  self.pressed = self.pressed || pointer.pressed
  self.released = self.released || pointer.released
  self.cancelled = self.cancelled || pointer.cancelled
  let held = held_keys(input)
  for key in held {
    if !self.held.contains(key) && !self.fresh.contains(key) {
      self.fresh.push(key)
    }
  }
  self.held = held
}

///|
fn[G : Game] Runner::move_focus(self : Runner[G]) -> Unit {
  let ids = self
    .current()
    .spots()
    .filter(spot => spot.button && spot.enabled)
    .map(spot => spot.id)
  self.focus = if ids.length() == 0 {
    ""
  } else {
    match ids.search(self.focus) {
      Some(index) => ids[(index + 1) % ids.length()]
      None => ids[0]
    }
  }
  self.canvas = None
}

///|
/// Keys that act on this step: the fresh ones, and those held long enough to
/// repeat.
fn[G] Runner::count_repeats(self : Runner[G]) -> Array[Key] {
  let repeats = self.fresh.copy()
  for key in self.held {
    let steps = self.held_steps.get(key).unwrap_or(0) + 1
    self.held_steps[key] = steps
    if steps > repeat_delay && (steps - repeat_delay) % repeat_interval == 0 {
      repeats.push(key)
    }
  }
  self.held_steps.retain((key, _) => self.held.contains(key))
  repeats
}

///|
/// The enabled spot this step presses: the one under the pointer, or else the
/// one a key reaches through its hotkey or the focus. "" for none.
fn[G] Runner::clicked(
  self : Runner[G],
  canvas : Canvas,
  under : Spot?,
) -> String {
  if self.pressed && under is Some(spot) && spot.enabled {
    return spot.id
  }
  let by_key = (spot : Spot) => {
    spot.enabled &&
    (
      (spot.hotkey is Some(key) && self.fresh.contains(key)) ||
      (spot.id == self.focus && self.fresh.contains(Enter))
    )
  }
  // What was drawn last lies on top.
  canvas.spots().iter().filter(by_key).fold(init="", (_, spot) => spot.id)
}

///|
fn[G : Game] Runner::step(self : Runner[G]) -> Unit {
  let keys = self.fresh
  let repeats = self.count_repeats()
  // The pointer may have moved since the canvas was drawn.
  self.canvas = None
  if keys.contains(Tab) {
    self.move_focus()
  }
  if keys.contains(Char('M')) {
    toggle_mute()
  }
  let canvas = self.current()
  let under = canvas.spot_at(self.x, self.y)
  if self.pressed {
    self.focus = ""
  }
  let click = self.clicked(canvas, under)
  let hover = under.map_or("", spot => spot.id)
  // Enter that pressed the focused button is spent.
  let spent = click != "" && click == self.focus
  self.game.step({
    tick: self.tick,
    x: self.x,
    y: self.y,
    down: self.down,
    pressed: self.pressed,
    released: self.released,
    hover,
    click,
    refused: if self.pressed && under is Some(spot) && !spot.enabled {
      spot.id
    } else {
      ""
    },
    drop: if self.released {
      hover
    } else {
      ""
    },
    cancel: self.cancelled || keys.contains(Escape),
    keys: if spent {
      keys.filter(key => key != Enter)
    } else {
      keys
    },
    held: self.held,
    repeats,
  })
  self.fresh = []
  self.pressed = false
  self.released = false
  self.cancelled = false
  self.tick += 1
  self.canvas = None
}

///|
/// Run a game in the page's canvas, or in the headless renderer when
/// `kagura play` or `just render` asked for a frame. The pictures in `sheets`
/// and the files of `sounds` start loading at once and are used as soon as they
/// have arrived.
pub fn[G : Game] run(
  game : G,
  title~ : String,
  width~ : Int32 = 960,
  height~ : Int32 = 540,
  sheets~ : Array[Sheet] = [],
  sounds? : Sounds,
) -> Unit {
  @hooks.install("#app")
  for sheet in sheets {
    sheet.load()
  }
  if sounds is Some(sounds) {
    sounds.load()
  }
  let runner = Runner::new(game, width, height, title~)
  let script = headless_script()
  let mut line = 0
  // A tool that plays the page stops its clock.
  let mut played = waits_for_script()
  publish_probe(
    width,
    height,
    () => runner.game.snapshot(),
    () => spots_json(runner.current().spots()).stringify(),
    () => runner.tick,
    () => {
      sheets.iter().all(sheet => sheet.settled()) &&
      sounds.map_or(true, sounds => sounds.settled())
    },
    source => runner.read(source),
    lines => {
      played = true
      runner.begin(Array::from_fixed_array(lines))
      runner.play_on().stringify()
    },
    () => runner.play_on().stringify(),
  )
  @engine.run(
    update=input => {
      if is_headless() {
        if script.length() > 0 {
          line = runner.follow(script, line)
        } else {
          runner.sample(input, 1.0, 1.0)
          runner.step()
        }
        return
      }
      if played {
        return
      }
      let (css_width, css_height) = @hooks.canvas_css_size().unwrap_or(
        (width.to_double(), height.to_double()),
      )
      runner.sample(
        input,
        width.to_double() / css_width,
        height.to_double() / css_height,
      )
      let now = @runtime.clock_now_ms()
      if runner.previous_ms >= 0.0 {
        runner.owed_ms = (runner.owed_ms + now - runner.previous_ms).min(100.0)
      }
      runner.previous_ms = now
      while runner.owed_ms >= step_ms {
        runner.owed_ms -= step_ms
        runner.step()
      }
    },
    draw=ctx => runner.current().present(ctx, title~),
    width~,
    height~,
    title~,
    canvas="#app",
  )
}

///|
fn spots_json(spots : Array[Spot]) -> Json {
  let list = spots.map(spot => {
    let value : Json = {
      "id": spot.id,
      "x": spot.x,
      "y": spot.y,
      "w": spot.w,
      "h": spot.h,
      "enabled": spot.enabled,
      "button": spot.button,
    }
    value
  })
  Json::array(list)
}
