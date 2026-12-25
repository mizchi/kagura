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
}

///|
/// A net that has just been thrown.
priv struct Cast {
  x : Double
  y : Double
  radius : Double
  color : Int32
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
  /// A night that can be continued.
  mut saved : @sim.World?
  /// Text of the night as this window last stored or found it.
  mut kept : String
  /// "Start over" was pressed once.
  mut sure : Bool
  mut told_chain : Bool
  mut met_meteor : Bool
  fx : @kit.Fx
  flying : @kit.Trails[Flying]
  casts : @kit.Trails[Cast]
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
/// The shortest night in ticks, or 0 when there is none yet.
fn read_record(text : String) -> Int32 {
  let record = @string.parse_int(text) catch { _ => 0 }
  record.max(0)
}

///|
/// The shorter of two nights, where 0 stands for none.
fn shorter(a : Int32, b : Int32) -> Int32 {
  if a == 0 || b == 0 {
    a.max(b)
  } else {
    a.min(b)
  }
}

///|
/// The title screen over whatever was stored. Damaged text counts as none.
fn Workshop::open(night : String, record : String) -> Workshop {
  let saved = @sim.World::load(night, @kit.host_seed())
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
    record: read_record(record),
    last_record: 0,
    saved,
    kept: night,
    sure: false,
    told_chain: false,
    met_meteor: false,
    fx: @kit.Fx::new(),
    flying: @kit.Trails::new(24),
    casts: @kit.Trails::new(16),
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
/// Leave the stored night for a new one, once the player has asked twice.
fn Workshop::start_over(self : Workshop, seed : Int32) -> Unit {
  if self.sure {
    self.begin(@sim.World::new(seed))
  } else {
    self.sure = true
  }
}

///|
/// A finished night cannot be taken up again, so the last one before it stays
/// until `finish` has stored the result.
fn Workshop::keep(self : Workshop) -> Unit {
  if self.world.done() {
    return
  }
  let text = self.world.save()
  if @kit.update(save_key, _ => text) {
    self.kept = text
  }
}

///|
/// A refusal is short, so it makes room for the hint sooner than news.
fn Workshop::refuse(self : Workshop, text : String) -> Unit {
  self.notice.refuse(text, ticks=130)
}

///|
impl @kit.Game for Workshop with fn step(self, frame) {
  self.fx.step()
  self.flying.step()
  self.casts.step()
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
    "fresh" => self.start_over(@kit.host_seed())
    _ => ()
  }
}

///|
fn Workshop::finish(self : Workshop) -> Unit {
  let ticks = self.world.ticks
  let mut before = self.record
  let stored = @kit.update(record_key, text => {
    // Another window may have finished a night since this one read the record.
    before = shorter(before, read_record(text))
    shorter(before, ticks).to_string()
  })
  self.last_record = before
  self.record = shorter(before, ticks)
  if stored {
    // By now the storage may hold the night of another window.
    let kept = self.kept
    @kit.update(save_key, text => if text == kept { "" } else { text })
    |> ignore
  }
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
