///|
#derive(Eq)
priv enum Screen {
  Title
  /// What is new on this map, and which side moves first.
  Briefing
  Play
  Over
}

///|
/// What the player is looking at. Nothing here has happened in the rules yet,
/// so every one of these can be backed out of.
priv enum Focus {
  Nothing
  /// Picked up, waiting for a destination.
  Picked(@sim.Troop, @sim.Reach)
  /// Standing on a tried destination, waiting for an order.
  Placed(@sim.Troop, @sim.Reach, Int32, @sim.Troop?)
  Shop(Int32)
  Foe(@sim.Troop)
  Ground(Int32)
}

///|
priv struct Tactics {
  mut stage : Int32
  mut world : @sim.World
  mut screen : Screen
  mut focus : Focus
  mut first : @sim.Side
  /// Extra infantry taken after a loss on this map.
  mut aid : Int32
  mut fast : Bool
  mut notice : String
  mut notice_ticks : Int32
  /// "End turn" was pressed once with units left to move.
  mut leaving : Bool
  mut ended : Int32
  /// Cell the arrow keys are on, or -1 while the pointer is in use.
  mut cursor : Int32
  /// Cell under the pointer or the keys, or -1.
  mut aim : Int32
  /// What the enemy did in its last turn, in short lines.
  log : Array[String]
  reel : Reel
  fx : @kit.Fx
}

///|
fn Tactics::new() -> Tactics {
  let world = @sim.World::new(@sim.stages[0])
  {
    stage: 0,
    world,
    screen: Title,
    focus: Nothing,
    first: Blue,
    aid: 0,
    fast: false,
    notice: "",
    notice_ticks: 0,
    leaving: false,
    ended: 0,
    cursor: -1,
    aim: -1,
    log: [],
    reel: Reel::new(world),
    fx: @kit.Fx::new(),
  }
}

///|
/// Set the board of a map up. Play starts separately, after the briefing.
fn Tactics::set_up(self : Tactics) -> Unit {
  self.world = @sim.World::new(
    @sim.stages[self.stage],
    first=self.first,
    aid=self.aid,
    seed=@kit.host_seed(),
  )
  self.reel.reset(self.world)
  self.focus = Nothing
  self.notice_ticks = 0
  self.leaving = false
  self.ended = 0
  self.cursor = -1
  self.log.clear()
  self.fx.clear()
}

///|
fn Tactics::begin(self : Tactics) -> Unit {
  self.set_up()
  self.screen = Play
  if self.aid > 0 {
    self.say(
      "助けの歩兵が\{self.aid}体、本陣のそばに加わりました。",
    )
  }
  @kit.play(Start)
}

///|
fn Tactics::go_to(self : Tactics, stage : Int32) -> Unit {
  self.stage = stage
  self.aid = 0
  self.first = Blue
  if stage == 0 {
    self.begin()
  } else {
    self.set_up()
    self.screen = Briefing
    @kit.play(Tick)
  }
}

///|
/// Replace the hint for a few seconds, for refusals and one-time news.
fn Tactics::say(self : Tactics, text : String) -> Unit {
  self.notice = text
  self.notice_ticks = 200
}

///|
fn Tactics::refuse(self : Tactics, text : String) -> Unit {
  self.say(text)
  @kit.play(Deny)
}

///|
impl @kit.Game for Tactics with fn step(self, frame) {
  self.fx.step()
  if self.notice_ticks > 0 {
    self.notice_ticks -= 1
  }
  match self.screen {
    Title =>
      match frame.click {
        "start" => self.go_to(0)
        "map2" => self.go_to(1)
        "map3" => self.go_to(2)
        _ => ()
      }
    Briefing =>
      match frame.click {
        "first" => {
          self.first = Blue
          self.begin()
        }
        "second" => {
          self.first = Red
          self.begin()
        }
        _ => ()
      }
    Over =>
      match frame.click {
        "retry" =>
          // A new win is worth more with the other side to move first, so a map
          // that was won asks again.
          if self.won() {
            self.go_to(self.stage)
          } else {
            self.begin()
          }
        "next" =>
          if self.won() {
            self.go_to((self.stage + 1) % @sim.stages.length())
          } else {
            self.aid += 1
            self.begin()
          }
        _ => ()
      }
    Play => self.play(frame)
  }
}

///|
fn Tactics::won(self : Tactics) -> Bool {
  self.world.winner is Some((Blue, _))
}

///|
fn Tactics::play(self : Tactics, frame : @kit.Frame) -> Unit {
  if frame.click == "speed" {
    self.fast = !self.fast
  }
  self.point(frame)
  // The replay comes first. On the player's own turn it is only a flourish, so
  // the next order cuts it short instead of being lost.
  if self.reel.busy() {
    let hurried = self.world.turn == Blue &&
      self.world.winner is None &&
      (frame.cancel || (frame.click != "" && frame.click != "speed"))
    let speed = if hurried { 1000 } else if self.fast { 3 } else { 1 }
    for _ in 0..<speed {
      self.advance_reel()
    }
    if self.reel.busy() {
      return
    }
  }
  if self.world.winner is Some(_) {
    if self.ended == 0 {
      @kit.play(if self.won() { Win } else { Lose })
    }
    self.ended += 1
    if self.ended > 70 {
      self.screen = Over
    }
    return
  }
  if self.world.turn == Blue {
    self.act(frame)
    self.reel.load(self.world)
    return
  }
  // Go on to the next move worth showing: a unit that stays put is not.
  while self.world.turn == Red && self.world.winner is None && !self.reel.busy() {
    if !self.world.think(self.world.stage.foe) {
      self.world.end_turn()
    }
    self.reel.load(self.world)
  }
}

///|
/// Follow the pointer, or the arrow keys once they are touched.
fn Tactics::point(self : Tactics, frame : @kit.Frame) -> Unit {
  let world = self.world
  self.aim = cell_of(frame.hover)
  for
    arrow in [
      (@kit.Key::Left, -1, 0),
      (@kit.Key::Right, 1, 0),
      (@kit.Key::Up, 0, -1),
      (@kit.Key::Down, 0, 1),
    ] {
    if frame.repeat(arrow.0) {
      let from = if self.cursor < 0 { world.base(Blue) } else { self.cursor }
      let (x, y) = world.spot(from)
      self.cursor = world.cell_at(
        (x + arrow.1).max(0).min(world.width - 1),
        (y + arrow.2).max(0).min(world.height - 1),
      )
    }
  }
  if frame.pressed {
    self.cursor = -1
  }
  if self.cursor >= 0 {
    self.aim = self.cursor
  }
}

///|
impl @kit.Game for Tactics with fn snapshot(self) {
  let screen = match self.screen {
    Title => "title"
    Briefing => "briefing"
    Play => "play"
    Over => "over"
  }
  let focus = match self.focus {
    Nothing => ""
    Picked(_, _) => "picked"
    Placed(_, _, _, _) => "placed"
    Shop(_) => "shop"
    Foe(_) => "foe"
    Ground(_) => "ground"
  }
  let state : Json = {
    "screen": screen,
    "map": self.stage + 1,
    "focus": focus,
    "busy": self.reel.busy(),
    "aid": self.aid,
    "world": self.world.snapshot(),
  }
  state.stringify()
}

///|
fn build_id(kind : @sim.UnitKind) -> String {
  match kind {
    Infantry => "build_infantry"
    Rocketeer => "build_rocketeer"
    Tank => "build_tank"
    Cannon => "build_cannon"
  }
}

///|
/// Spot id of a board cell. Every cell has its own, so a script can name one.
fn cell_id(cell : Int32) -> String {
  "cell_\{cell}"
}

///|
/// Cell of a spot id, or -1 for anything that is not on the board.
fn cell_of(id : String) -> Int32 {
  guard id.strip_prefix("cell_") is Some(digits) else { return -1 }
  digits.iter().fold(init=0, (value, ch) => value * 10 + (ch.to_int() - '0'))
}
