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
/// Its name in `flow/definition.mbt`.
fn Screen::id(self : Screen) -> String {
  match self {
    Title => "title"
    Play => "play"
    Briefing => "briefing"
    Over => "over"
  }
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
  screen : @scene_flow.SceneState[Screen]
  mut focus : Focus
  mut first : @sim.Side
  /// Extra infantry taken after a loss on this map.
  mut aid : Int32
  mut fast : Bool
  notice : @kit.Notice
  /// "End turn" was pressed once with units left to move.
  mut leaving : Bool
  mut ended : Int32
  /// Cell the arrow keys are on, or -1 while the pointer is in use.
  mut cursor : Int32
  /// Cell under the pointer or the keys, or -1.
  mut aim : Int32
  /// What the enemy did in its last turn, in short lines.
  log : Array[String]
  mut reel : Reel
  fx : @kit.Fx
}

///|
fn Tactics::new() -> Tactics {
  let world = @sim.World::new(@sim.stages[0])
  {
    stage: 0,
    world,
    screen: @scene_flow.SceneState::new(@flow.definition(), Title, Screen::id),
    focus: Nothing,
    first: Blue,
    aid: 0,
    fast: false,
    notice: @kit.Notice::new(ticks=200),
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
  self.reel = Reel::new(self.world)
  self.focus = Nothing
  self.notice.clear()
  self.leaving = false
  self.ended = 0
  self.cursor = -1
  self.log.clear()
  self.fx.clear()
}

///|
fn Tactics::begin(self : Tactics) -> Unit {
  self.set_up()
  self.screen.show(Play)
  if self.aid > 0 {
    self.notice.say(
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
    self.screen.show(Briefing)
    @kit.play(Tick)
  }
}

///|
impl @kit.Game for Tactics with fn step(self, frame) {
  self.fx.step()
  self.notice.step()
  match self.screen.current() {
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
  if self.reel.busy() {
    self.replay(frame)
  }
  if self.reel.busy() {
    return
  }
  if self.world.winner is Some(_) {
    self.wind_up()
  } else if self.world.turn == Blue {
    self.act(frame)
    self.reel.load()
  } else {
    self.move_enemy()
  }
}

///|
/// Show more of what happened. On the player's own turn that is only a
/// flourish, so the next order cuts it short instead of being lost.
fn Tactics::replay(self : Tactics, frame : @kit.Frame) -> Unit {
  let hurried = self.world.turn == Blue &&
    self.world.winner is None &&
    (frame.cancel || (frame.click != "" && frame.click != "speed"))
  let speed = if hurried { 1000 } else if self.fast { 3 } else { 1 }
  for _ in 0..<speed {
    self.advance_reel()
  }
}

///|
/// Let the last moment be seen before the result covers it.
fn Tactics::wind_up(self : Tactics) -> Unit {
  if self.ended == 0 {
    @kit.play(if self.won() { Win } else { Lose })
  }
  self.ended += 1
  if self.ended > 70 {
    self.screen.show(Over)
  }
}

///|
/// Go on to the next move worth showing: a unit that stays put is not.
fn Tactics::move_enemy(self : Tactics) -> Unit {
  while self.world.turn == Red && self.world.winner is None && !self.reel.busy() {
    if !self.world.think(self.world.stage.foe) {
      self.world.end_turn()
    }
    self.reel.load()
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
      let (x, y) = world.grid.place(from)
      self.cursor = world.grid.cell(
        (x + arrow.1).clamp(min=0, max=world.grid.columns - 1),
        (y + arrow.2).clamp(min=0, max=world.grid.rows - 1),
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
  let screen = self.screen.id()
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
  "build_\{kind.name()}"
}

///|
/// Spot id of a board cell. Every cell has its own, so a script can name one.
fn cell_id(cell : Int32) -> String {
  "cell_\{cell}"
}

///|
/// Cell of a spot id, or -1 for anything that is not on the board.
fn cell_of(id : String) -> Int32 {
  match @kit.spot_numbers(id, "cell_") {
    [cell] => cell
    _ => -1
  }
}
