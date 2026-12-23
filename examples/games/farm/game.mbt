///|
#derive(Eq)
priv enum Screen {
  Title
  Play
  Over
}

///|
/// What is open on top of the valley.
priv enum Window {
  Closed
  /// The morning's one new thing.
  News
  Seeds
  Tools
  MineGate
  /// Asking again before a day ends with work undone.
  Bedtime
  Evening(@sim.Report)
}

///|
priv struct Farm {
  mut world : @sim.World
  mut screen : Screen
  mut window : Window
  mut hand : @sim.Hand
  errands : Array[Errand]
  /// The job a drag repeats on every cell it crosses.
  mut brush : @sim.Job?
  /// Walking home to sleep, out of the mine first if need be.
  mut homing : Bool
  /// Steps until the hero moves again.
  mut wait : Int32
  /// Where the hero is drawn, in cells.
  mut hero_x : Double
  mut hero_y : Double
  mut faces_left : Bool
  /// Moved by keys last, so the cell Space works on is marked.
  mut by_keys : Bool
  /// Where the pointer was; moving it takes the mark back from the keys.
  mut pointer : (Double, Double)
  /// Tool shown over the last worked cell, and for how much longer.
  mut swing : ((Int32, Int32), Double, Double)?
  mut swing_ticks : Int32
  mut notice : String
  mut notice_ticks : Int32
  /// Steps of the fade that ends a day.
  mut fade : Int32
  fx : @kit.Fx
}

///|
let cell : Double = 40.0

///|
let board_x : Double = 8.0

///|
let board_y : Double = 44.0

///|
let walk_ticks : Int32 = 4

///|
let work_ticks : Int32 = 7

///|
let fade_ticks : Int32 = 26

///|
fn Farm::new() -> Farm {
  let world = @sim.World::new(@kit.host_seed())
  {
    world,
    screen: Title,
    window: Closed,
    hand: Seed(Radish),
    errands: [],
    brush: None,
    homing: false,
    wait: 0,
    hero_x: world.x.to_double(),
    hero_y: world.y.to_double(),
    faces_left: false,
    by_keys: false,
    pointer: (-1.0, -1.0),
    swing: None,
    swing_ticks: 0,
    notice: "",
    notice_ticks: 0,
    fade: 0,
    fx: @kit.Fx::new(),
  }
}

///|
fn Farm::restart(self : Farm) -> Unit {
  self.world = @sim.World::new(@kit.host_seed())
  self.screen = Play
  self.window = Closed
  self.hand = Seed(Radish)
  self.stop()
  self.fade = 0
  self.notice_ticks = 0
  self.swing_ticks = 0
  self.fx.clear()
  self.jump_to_hero()
  @kit.play(Start)
}

///|
fn Farm::stop(self : Farm) -> Unit {
  self.errands.clear()
  self.brush = None
  self.homing = false
}

///|
/// Draw the hero where the rules say, without sliding there.
fn Farm::jump_to_hero(self : Farm) -> Unit {
  self.hero_x = self.world.x.to_double()
  self.hero_y = self.world.y.to_double()
}

///|
/// Replace the hint for a moment, for refusals and one-time news.
fn Farm::say(self : Farm, text : String) -> Unit {
  self.notice = text
  self.notice_ticks = 170
}

///|
fn Farm::refuse(self : Farm, text : String) -> Unit {
  self.stop()
  self.say(text)
  @kit.play(Deny)
}

///|
impl @kit.Game for Farm with fn step(self, frame) {
  self.fx.step()
  if self.notice_ticks > 0 {
    self.notice_ticks -= 1
  }
  if self.swing_ticks > 0 {
    self.swing_ticks -= 1
  }
  if self.world.facing.0 != 0 {
    self.faces_left = self.world.facing.0 < 0
  }
  let slide = 1.0 / walk_ticks.to_double()
  self.hero_x = slide_to(self.hero_x, self.world.x.to_double(), slide)
  self.hero_y = slide_to(self.hero_y, self.world.y.to_double(), slide)
  match self.screen {
    Title | Over =>
      if frame.click == "start" || frame.click == "retry" {
        self.restart()
      }
    Play =>
      if self.fade > 0 {
        self.fade -= 1
        if self.fade == 0 {
          self.end_day()
        }
      } else if self.window is Closed {
        self.act(frame)
        self.pace()
      } else {
        self.use_window(frame)
      }
  }
}

///|
fn slide_to(from : Double, to : Double, step : Double) -> Double {
  if (to - from).abs() <= step {
    to
  } else if to > from {
    from + step
  } else {
    from - step
  }
}

///|
/// The player's part of a step in the valley or the mine.
fn Farm::act(self : Farm, frame : @kit.Frame) -> Unit {
  if frame.cancel {
    self.stop()
  }
  if !frame.down {
    self.brush = None
  }
  if frame.click != "" || self.pointer != (frame.x, frame.y) {
    self.by_keys = false
    self.pointer = (frame.x, frame.y)
  }
  match frame.click {
    "" =>
      if self.brush is Some(_) && frame.hover == "board" {
        self.paint(frame.x, frame.y)
      }
    "board" => self.click_board(frame.x, frame.y)
    "home" => {
      self.stop()
      self.homing = true
      @kit.play(Tick)
    }
    "leave" => {
      self.stop()
      self.errands.push({
        x: @sim.cave_exit.0,
        y: @sim.cave_exit.1,
        hand: self.hand,
        job: None,
      })
      @kit.play(Tick)
    }
    id =>
      for hand in self.hands() {
        if id == hand_id(hand) {
          self.hand = hand
          @kit.play(Tick)
        }
      }
  }
  if self.wait == 0 {
    self.use_keys(frame)
  }
}

///|
/// Arrow keys and WASD walk; Space works on the cell underfoot or ahead.
fn Farm::use_keys(self : Farm, frame : @kit.Frame) -> Unit {
  fn held(arrow : @kit.Key, letter : Char) {
    frame.is_held(arrow) ||
    frame.is_held(Char(letter)) ||
    frame.key(arrow) ||
    frame.key(Char(letter))
  }

  let direction = if held(Left, 'A') {
    (-1, 0)
  } else if held(Right, 'D') {
    (1, 0)
  } else if held(Up, 'W') {
    (0, -1)
  } else if held(Down, 'S') {
    (0, 1)
  } else {
    (0, 0)
  }
  if direction != (0, 0) {
    self.stop()
    self.by_keys = true
    if self.world.walk(direction.0, direction.1) {
      self.wait = walk_ticks
    }
    return
  }
  if frame.is_held(Space) || frame.key(Space) {
    self.stop()
    self.by_keys = true
    let (x, y) = self.key_target()
    if self.world.task_at(x, y, self.hand) is Some(task) {
      self.errands.push({ x, y, hand: self.hand, job: Some(task.job), })
    } else if frame.key(Space) {
      self.click_cell(x, y)
    }
  }
}

///|
/// What Space works on: the cell underfoot while it needs something, then the
/// one ahead.
fn Farm::key_target(self : Farm) -> (Int32, Int32) {
  let world = self.world
  if world.floor == 0 &&
    world.task_at(world.x, world.y, self.hand) is Some({ problem: "", .. }) {
    (world.x, world.y)
  } else {
    self.faced()
  }
}

///|
/// The cell in front of the hero.
fn Farm::faced(self : Farm) -> (Int32, Int32) {
  let world = self.world
  (world.x + world.facing.0, world.y + world.facing.1)
}

///|
fn to_cell(x : Double, y : Double) -> (Int32, Int32) {
  (
    ((x - board_x) / cell).floor().to_int(),
    ((y - board_y) / cell).floor().to_int(),
  )
}

///|
fn to_screen(x : Int32, y : Int32) -> (Double, Double) {
  (
    board_x + (x.to_double() + 0.5) * cell,
    board_y + (y.to_double() + 0.5) * cell,
  )
}

///|
fn Farm::open_door(self : Farm, place : @sim.Ground) -> Unit {
  match place {
    House => self.go_to_bed(sure=false)
    Shop => {
      self.window = Seeds
      @kit.play(Tick)
    }
    MineMouth => {
      self.window = MineGate
      @kit.play(Tick)
    }
    _ => ()
  }
}

///|
/// `sure` is a press of the bed button; a click on the house may be a slip, so
/// it also asks when there is strength left.
fn Farm::go_to_bed(self : Farm, sure~ : Bool) -> Unit {
  let world = self.world
  let dry = world.count_plots(plot => plot.thirsty())
  if (dry > 0 && world.stamina >= world.water_cost()) ||
    (!sure && world.stamina >= 20) {
    self.window = Bedtime
    @kit.play(Deny)
  } else {
    self.fade = fade_ticks
  }
}

///|
fn Farm::end_day(self : Farm) -> Unit {
  self.window = Evening(self.world.sleep())
  self.stop()
  self.wait = 0
  self.fx.clear()
  self.notice_ticks = 0
  self.hand = self.sowable()
  self.jump_to_hero()
  if self.world.status != Playing {
    @kit.play(if self.world.status == Won { Win } else { Lose })
  } else {
    @kit.play(LevelUp)
  }
}

///|
impl @kit.Game for Farm with fn snapshot(self) {
  let screen = match self.screen {
    Title => "title"
    Play => "play"
    Over => "over"
  }
  let window = match self.window {
    Closed => ""
    News => "news"
    Seeds => "seeds"
    Tools => "tools"
    MineGate => "mine"
    Bedtime => "bedtime"
    Evening(_) => "evening"
  }
  "{\"screen\":\"\{screen}\",\"window\":\"\{window}\",\"errands\":\{self.errands.length()},\"world\":\{self.world.snapshot()}}"
}
