///|
#derive(Eq)
priv enum Screen {
  Title
  Play
  Over
}

///|
/// Its name in `flow/definition.mbt`.
fn Screen::id(self : Screen) -> String {
  match self {
    Title => "title"
    Play => "play"
    Over => "over"
  }
}

///|
/// Play stands still while one of these is open.
#derive(Eq)
priv enum Window {
  Closed
  ChooseStyle
  ChooseLens
  Voyages
  Dawn
  Menu
}

///|
/// A star on its way from the net to the counter.
priv struct Flying {
  x : Double
  y : Double
  color : Int32
  mut age : Int32
}

///|
priv struct Cast {
  x : Double
  y : Double
  radius : Double
  color : Int32
  mut age : Int32
}

///|
priv struct Workshop {
  mut world : @sim.World
  screen : @scene_flow.SceneState[Screen]
  mut window : Window
  notice : @kit.Notice
  /// Goods whose arrival has been announced.
  known : Array[@sim.Good]
  /// A throw asked for just before the net was ready.
  mut asked : (Double, Double)?
  /// Steps the pointer has been held on one counter button.
  mut held : Int32
  /// Steps since the lamp was lit.
  mut ended : Int32
  /// Steps of dawn light left on the screen.
  mut dawn_light : Int32
  /// Fastest finish in ticks, or 0.
  mut record : Int32
  /// What it was before this night ended.
  mut last_record : Int32
  /// Text of a night that can be continued.
  mut saved : @sim.World?
  /// "Start over" was pressed once.
  mut sure : Bool
  mut told_chain : Bool
  mut met_meteor : Bool
  fx : @kit.Fx
  flying : Array[Flying]
  casts : Array[Cast]
}

///|
let save_key : String = "kagura.incremental.night"

///|
let record_key : String = "kagura.incremental.record"

///|
/// Corner of the scene on the screen.
let scene_x : Double = 8.0

///|
let scene_y : Double = 44.0

///|
let scene_h : Double = 432.0

///|
fn Workshop::new() -> Workshop {
  Workshop::open(@kit.load(save_key), @kit.load(record_key))
}

///|
/// The title screen over whatever was stored. Damaged text counts as none.
fn Workshop::open(night : String, record : String) -> Workshop {
  let saved = @sim.World::load(night, @kit.host_seed())
  let record = @string.parse_int(record) catch { _ => 0 }
  {
    world: saved.unwrap_or(@sim.World::new(@kit.host_seed())),
    screen: @scene_flow.SceneState::new(@flow.definition(), Title, Screen::id),
    window: Closed,
    notice: @kit.Notice::new(ticks=300),
    known: [Helper],
    asked: None,
    held: 0,
    ended: 0,
    dawn_light: 0,
    record: record.max(0),
    last_record: 0,
    saved,
    sure: false,
    told_chain: false,
    met_meteor: false,
    fx: @kit.Fx::new(),
    flying: [],
    casts: [],
  }
}

///|
fn Workshop::begin(self : Workshop, world : @sim.World) -> Unit {
  self.world = world
  self.screen.show(Play)
  self.window = Closed
  self.saved = None
  self.sure = false
  // Whoever has built something has met the chain.
  self.told_chain = world.floor > 0
  self.met_meteor = false
  self.notice.clear()
  self.asked = None
  self.ended = 0
  self.dawn_light = 0
  self.fx.clear()
  self.clear_counter()
  self.keep()
  @kit.play(Start)
}

///|
fn Workshop::keep(self : Workshop) -> Unit {
  @kit.save(save_key, self.world.save())
}

///|
/// A refusal is short, so it makes room for the hint sooner than news.
fn Workshop::refuse(self : Workshop, text : String) -> Unit {
  self.notice.refuse(text, ticks=130)
}

///|
impl @kit.Game for Workshop with fn step(self, frame) {
  self.fx.step()
  for star in self.flying {
    star.age += 1
  }
  self.flying.retain(star => star.age < 24)
  for cast in self.casts {
    cast.age += 1
  }
  self.casts.retain(cast => cast.age < 16)
  self.notice.step()
  if self.dawn_light > 0 {
    self.dawn_light -= 1
  }
  match self.screen.current() {
    Title => self.step_title(frame)
    Over =>
      if frame.click == "retry" {
        self.begin(@sim.World::new(@kit.host_seed() + frame.tick))
      }
    Play =>
      if self.world.done() {
        self.ended += 1
        self.world.step()
        self.react()
        if self.ended > 240 {
          self.screen.show(Over)
        }
      } else if self.window != Closed {
        self.step_window(frame)
      } else {
        self.act(frame)
        self.world.step()
        if self.world.ticks % 300 == 0 {
          self.keep()
        }
        self.react()
        self.open_choice()
      }
  }
}

///|
fn Workshop::step_title(self : Workshop, frame : @kit.Frame) -> Unit {
  match frame.click {
    "start" =>
      match self.saved {
        Some(world) => self.begin(world)
        None => self.begin(@sim.World::new(@kit.host_seed()))
      }
    "fresh" =>
      if self.sure {
        self.begin(@sim.World::new(@kit.host_seed()))
      } else {
        self.sure = true
      }
    _ => ()
  }
}

///|
/// The choices that come with a part of the lighthouse open by themselves.
fn Workshop::open_choice(self : Workshop) -> Unit {
  if self.window == Closed && self.dawn_light == 0 {
    if self.world.must_choose_style() {
      self.window = ChooseStyle
    } else if self.world.must_choose_lens() {
      self.window = ChooseLens
    }
  }
}

///|
let good_keys : String = "1234567"

///|
/// The player's part of a step.
fn Workshop::act(self : Workshop, frame : @kit.Frame) -> Unit {
  self.throw_net(frame)
  if frame.cancel {
    self.window = Menu
  }
  for i, good in @sim.goods {
    let id = buy_id(good)
    let key = @kit.Key::Char(good_keys[i].unsafe_to_char())
    let holding = frame.down && frame.hover == id
    let repeating = holding && self.held > 22 && self.held % 7 == 0
    if pushed(frame, id) || frame.key(key) {
      self.buy(good)
    } else if (repeating || frame.repeat(key)) &&
      self.world.buy_problem(good) == "" {
      self.buy(good)
    }
  }
  self.held = if frame.down { self.held + 1 } else { 0 }
  if pushed(frame, "floor") || frame.key(Char('T')) {
    self.build()
  }
  match frame.click {
    "voyage" => {
      self.window = Voyages
      @kit.play(Tick)
    }
    "dawn" => {
      self.window = Dawn
      @kit.play(Tick)
    }
    "menu" => {
      self.window = Menu
      @kit.play(Tick)
    }
    _ => ()
  }
  if frame.pressed && frame.click == "" && frame.hover == "dawn" {
    self.refuse(
      "いまの夜は、いちばん集めた夜にまだ届いていません。届くまで種は増えません。",
    )
  }
}

///|
/// A press on a button, also on one that is refused, so the reason can be told.
fn pushed(frame : @kit.Frame, id : String) -> Bool {
  frame.click == id || (frame.pressed && frame.hover == id)
}

///|
/// Pressing or holding on the sky throws the net. A press just before it is
/// wound back is remembered.
fn Workshop::throw_net(self : Workshop, frame : @kit.Frame) -> Unit {
  let world = self.world
  let over = frame.hover == "sky"
  let wants = over && (frame.down || frame.pressed || frame.is_held(Space))
  if wants {
    if world.winding == 0 || (frame.pressed && world.winding < 14) {
      self.asked = Some((frame.x - scene_x, frame.y - scene_y))
    }
  } else if frame.key(Space) && !over {
    self.refuse(
      "空の上にカーソルを置いてから Space を押します。",
    )
  }
  if world.winding == 0 && self.asked is Some((x, y)) {
    self.asked = None
    world.throw_net(x, y) |> ignore
  }
}

///|
fn Workshop::buy(self : Workshop, good : @sim.Good) -> Unit {
  let world = self.world
  if !self.known.contains(good) {
    return
  }
  let problem = world.buy_problem(good)
  if problem != "" {
    self.refuse(problem + self.shortage(good))
    return
  }
  world.buy(good) |> ignore
  let count = world.count(good)
  if good.is_machine() && count % @sim.milestone == 0 {
    self.notice.say(
      "\{good_name(good)}が\{count}\{counter(good)}になり、働きが2倍になりました。",
      ticks=200,
    )
    @kit.play(LevelUp)
  } else {
    @kit.play(Place, pitch=1.0 + (count % @sim.milestone).to_double() * 0.08)
  }
}

///|
/// How long the missing stardust takes, for a refusal.
fn Workshop::shortage(self : Workshop, good : @sim.Good) -> String {
  let world = self.world
  if world.count(good) >= good.limit() {
    ""
  } else {
    "あと \{amount(world.cost(good) - world.dust)} です。"
  }
}

///|
fn Workshop::build(self : Workshop) -> Unit {
  let problem = self.world.floor_problem()
  if problem != "" {
    self.refuse(problem)
  } else {
    self.world.build_floor() |> ignore
    self.keep()
  }
}

///|
fn Workshop::step_window(self : Workshop, frame : @kit.Frame) -> Unit {
  let world = self.world
  match self.window {
    ChooseStyle =>
      match frame.click {
        "hands" => self.settle_style(Hands)
        "gears" => self.settle_style(Gears)
        _ => ()
      }
    ChooseLens =>
      match frame.click {
        "meteors" => self.settle_lens(Meteors)
        "harbor" => self.settle_lens(Harbor)
        _ => ()
      }
    Voyages => {
      for port in @sim.ports {
        if frame.click == port_id(port) && world.sail(port) {
          self.window = Closed
          self.keep()
          @kit.play(Start)
        }
      }
      if frame.click == "close" || frame.cancel {
        self.window = Closed
      }
    }
    Dawn =>
      if frame.click == "accept" {
        if world.dawn() {
          self.window = Closed
          self.keep()
          self.react()
        }
      } else if frame.click == "close" || frame.cancel {
        self.window = Closed
      }
    Menu =>
      if frame.click == "close" || frame.cancel {
        self.window = Closed
        self.sure = false
      } else if frame.click == "fresh" {
        if self.sure {
          self.begin(@sim.World::new(@kit.host_seed() + world.ticks))
        } else {
          self.sure = true
        }
      }
    Closed => ()
  }
}

///|
fn Workshop::settle_style(self : Workshop, style : @sim.Style) -> Unit {
  self.world.choose_style(style)
  self.window = Closed
  self.notice.say(
    match style {
      Hands =>
        "網で取る星くずが\{tenths(@sim.hands_bonus)}倍になりました。網もすぐ投げ直せます。"
      Gears =>
        "仕組みの働きが\{tenths(@sim.gears_bonus)}倍になりました。3個以上まとめて取ると、しばらく2倍速で動きます。"
    },
  )
  self.keep()
  @kit.play(LevelUp)
}

///|
fn Workshop::settle_lens(self : Workshop, lens : @sim.Lens) -> Unit {
  self.world.choose_lens(lens)
  self.window = Closed
  self.notice.say(
    match lens {
      Meteors =>
        "左から金の流れ星が来ます。速いので、通り道に網を投げて待ち受けます。"
      Harbor =>
        "遠征が半分の時間で終わり、成功しやすくなりました。船を休ませずに出します。"
    },
  )
  self.keep()
  @kit.play(LevelUp)
}

///|
fn Workshop::finish(self : Workshop) -> Unit {
  let ticks = self.world.ticks
  self.last_record = self.record
  if self.record == 0 || ticks < self.record {
    self.record = ticks
    @kit.save(record_key, ticks.to_string())
  }
  @kit.save(save_key, "")
}

///|
impl @kit.Game for Workshop with fn snapshot(self) {
  let screen = self.screen.id()
  let window = match self.window {
    Closed => ""
    ChooseStyle => "style"
    ChooseLens => "lens"
    Voyages => "voyages"
    Dawn => "dawn"
    Menu => "menu"
  }
  "{\"screen\":\"\{screen}\",\"window\":\"\{window}\",\"world\":\{self.world.snapshot()}}"
}
