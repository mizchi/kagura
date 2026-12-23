///|
#derive(Eq)
priv enum Screen {
  Title
  Play
  Over
}

///|
/// What a click on the board means.
priv enum Tool {
  Nothing
  Place(@sim.TowerKind)
  Throw
  Inspect(@sim.Tower)
}

///|
/// A line or blast left behind by a shot.
priv struct Trace {
  kind : @sim.TowerKind
  from : (Double, Double)
  to : (Double, Double)
  mut age : Int32
}

///|
priv struct TowerDefense {
  mut world : @sim.World
  mut screen : Screen
  mut tool : Tool
  mut fast : Bool
  mut notice : String
  mut notice_ticks : Int32
  /// Steps since the game ended, to let the last moment be seen.
  mut ended : Int32
  /// Tower kinds the player has built, so a new one can be marked.
  tried : Array[@sim.TowerKind]
  fx : @kit.Fx
  traces : Array[Trace]
}

///|
let cell : Double = 48.0

///|
let board_x : Double = 8.0

///|
let board_y : Double = 48.0

///|
fn TowerDefense::new() -> TowerDefense {
  {
    world: @sim.World::new(),
    screen: Title,
    tool: Place(Bow),
    fast: false,
    notice: "",
    notice_ticks: 0,
    ended: 0,
    tried: [],
    fx: @kit.Fx::new(),
    traces: [],
  }
}

///|
fn TowerDefense::restart(self : TowerDefense) -> Unit {
  self.world = @sim.World::new()
  self.screen = Play
  self.tool = Place(Bow)
  self.notice_ticks = 0
  self.ended = 0
  self.fx.clear()
  self.traces.clear()
}

///|
/// Replace the hint for two seconds, for refusals and one-time news.
fn TowerDefense::say(self : TowerDefense, text : String) -> Unit {
  self.notice = text
  self.notice_ticks = 130
}

///|
fn TowerDefense::refuse(self : TowerDefense, text : String) -> Unit {
  self.say(text)
  @kit.play(Deny)
}

///|
impl @kit.Game for TowerDefense with fn step(self, frame) {
  self.fx.step()
  for trace in self.traces {
    trace.age += 1
  }
  self.traces.retain(trace => trace.age < 14)
  if self.notice_ticks > 0 {
    self.notice_ticks -= 1
  }
  match self.screen {
    Title =>
      if frame.click == "start" {
        self.restart()
        @kit.play(Start)
      }
    Over =>
      if frame.click == "retry" {
        self.restart()
        @kit.play(Start)
      }
    Play => {
      if self.world.status == Playing {
        self.act(frame)
        for _ in 0..<(if self.fast { 2 } else { 1 }) {
          self.world.step()
        }
      } else {
        self.ended += 1
        if self.ended > 70 {
          self.screen = Over
        }
      }
      self.react()
    }
  }
}

///|
/// The player's part of a step.
fn TowerDefense::act(self : TowerDefense, frame : @kit.Frame) -> Unit {
  if frame.cancel {
    self.tool = Nothing
  }
  match frame.click {
    "" => ()
    "board" => self.click_board(frame.x, frame.y)
    "call" => {
      let bonus = self.world.call_wave()
      if bonus > 0 {
        self.say(
          "早く呼んだので \{bonus} ゴールドもらいました。",
        )
      }
      @kit.play(Start)
    }
    "speed" => self.fast = !self.fast
    "boulder" =>
      if self.tool is Throw {
        self.tool = Nothing
      } else {
        self.tool = Throw
        @kit.play(Tick)
      }
    "upgrade" =>
      if self.tool is Inspect(tower) && self.world.upgrade(tower) {
        let (x, y) = to_screen(tower.center())
        self.fx.burst(x, y, @kit.gold, count=14)
        @kit.play(LevelUp)
      }
    "sell" =>
      if self.tool is Inspect(tower) {
        self.world.sell(tower)
        self.tool = Nothing
        @kit.play(Coin)
      }
    "close" => self.tool = Nothing
    id =>
      for kind in @sim.tower_kinds {
        if id == build_id(kind) {
          self.tool = Place(kind)
          @kit.play(Tick)
        }
      }
  }
}

///|
fn TowerDefense::click_board(
  self : TowerDefense,
  x : Double,
  y : Double,
) -> Unit {
  let world = self.world
  let (bx, by) = ((x - board_x) / cell, (y - board_y) / cell)
  let (column, row) = (bx.floor().to_int(), by.floor().to_int())
  if self.tool is Throw {
    world.drop_boulder(bx, by) |> ignore
    self.tool = Nothing
    return
  }
  if world.tower_at(column, row) is Some(tower) {
    self.tool = Inspect(tower)
    @kit.play(Tick)
    return
  }
  if self.enemy_near(bx, by) is Some(enemy) {
    world.toggle_focus(enemy)
    @kit.play(Tick)
    return
  }
  guard self.tool is Place(kind) else {
    self.tool = Nothing
    return
  }
  let problem = world.build_problem(kind, column, row)
  if problem != "" {
    self.refuse(problem)
    return
  }
  let helped = world.gold < kind.stats(1).cost
  world.build(kind, column, row) |> ignore
  if helped {
    self.say("足りない分を救援費で補いました。")
  }
  if !self.tried.contains(kind) {
    self.tried.push(kind)
  }
  let (sx, sy) = to_screen((column.to_double() + 0.5, row.to_double() + 0.5))
  self.fx.burst(sx, sy, tower_color(kind))
  @kit.play(Place)
  if !world.affords(kind.stats(1).cost) {
    self.tool = Nothing
  }
}

///|
/// The enemy under a board point, generous enough for a finger.
fn TowerDefense::enemy_near(
  self : TowerDefense,
  x : Double,
  y : Double,
) -> @sim.Enemy? {
  let mut best : @sim.Enemy? = None
  let mut nearest = 0.6
  for enemy in self.world.enemies {
    let (ex, ey) = enemy.position()
    let far = (ex - x).abs().max((ey - y).abs())
    if far < nearest {
      nearest = far
      best = Some(enemy)
    }
  }
  best
}

///|
/// Turn what happened in the rules into sound and effects.
fn TowerDefense::react(self : TowerDefense) -> Unit {
  let mut shot = false
  for event in self.world.events {
    match event {
      Fired(kind, from, to) => {
        self.traces.push({ kind, from, to, age: 0, })
        if !shot {
          shot = true
          match kind {
            Bow => @kit.play(Shoot)
            Cannon => @kit.play(Hit, pitch=0.6)
            Frost => @kit.play(Shoot, pitch=1.8)
          }
        }
      }
      Hurt(at, damage) =>
        if damage >= 10 {
          let (x, y) = to_screen(at)
          self.fx.pop(x, y - 22.0, damage.to_string(), @kit.ink)
        }
      Killed(at, kind) => {
        let (x, y) = to_screen(at)
        self.fx.burst(x, y, enemy_color(kind), count=9)
        self.fx.pop(x, y - 6.0, "+\{kind.stats().bounty}", @kit.gold)
        @kit.play(Coin, pitch=0.8)
      }
      Leaked(harm) => {
        let (x, y) = to_screen(@sim.road_point(@sim.road_length))
        self.fx.pop(x - 20.0, y - 40.0, "耐久 -\{harm}", @kit.bad)
        self.fx.shake(9.0)
        @kit.play(Hurt)
      }
      Called(wave) =>
        self.fx.pop(368.0, 250.0, "第\{wave}波", @kit.gold, size=3.0)
      Cleared(earned, _) => {
        self.fx.pop(
          368.0,
          250.0,
          "防衛成功 +\{earned}",
          @kit.good,
          size=2.0,
        )
        @kit.play(LevelUp)
      }
      Boulder(at) => {
        let (x, y) = to_screen(at)
        self.fx.burst(x, y, 0xc9b79c, count=30, speed=5.0)
        self.fx.shake(12.0)
        @kit.play(Hit, pitch=0.4)
      }
    }
  }
  self.world.events.clear()
  if self.world.status != Playing && self.ended == 1 {
    @kit.play(if self.world.status == Won { Win } else { Lose })
  }
  // A sold or replaced tower must not stay selected.
  if self.tool is Inspect(tower) &&
    self.world.tower_at(tower.column, tower.row) is None {
    self.tool = Nothing
  }
}

///|
impl @kit.Game for TowerDefense with fn snapshot(self) {
  let screen = match self.screen {
    Title => "title"
    Play => "play"
    Over => "over"
  }
  "{\"screen\":\"\{screen}\",\"world\":\{self.world.snapshot()}}"
}

///|
fn to_screen(at : (Double, Double)) -> (Double, Double) {
  (board_x + at.0 * cell, board_y + at.1 * cell)
}
