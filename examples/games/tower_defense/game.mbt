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
}

///|
priv struct TowerDefense {
  mut world : @sim.World
  screen : @scene_flow.SceneState[Screen]
  mut tool : Tool
  mut fast : Bool
  notice : @kit.Notice
  /// Steps since the game ended, to let the last moment be seen.
  mut ended : Int32
  /// Tower kinds the player has built, so a new one can be marked.
  tried : Array[@sim.TowerKind]
  fx : @kit.Fx
  traces : @kit.Trails[Trace]
  cutscenes : @kit.Cutscenes[@kit.Camera]
  /// The general was introduced in this game.
  mut met : Bool
}

///|
let board : @kit.Board = {
  x: 8.0,
  y: 48.0,
  cell: 48.0,
  columns: @sim.grid.columns,
  rows: @sim.grid.rows,
}

///|
fn TowerDefense::new() -> TowerDefense {
  {
    world: @sim.World::new(),
    screen: @scene_flow.SceneState::new(@flow.definition(), Title, Screen::id),
    tool: Place(Bow),
    fast: false,
    notice: @kit.Notice::new(ticks=130),
    ended: 0,
    tried: [],
    fx: @kit.Fx::new(),
    traces: @kit.Trails::new(14),
    cutscenes: @kit.Cutscenes::new(),
    met: false,
  }
}

///|
fn TowerDefense::restart(self : TowerDefense) -> Unit {
  self.world = @sim.World::new()
  self.screen.show(Play)
  self.tool = Place(Bow)
  self.notice.clear()
  self.ended = 0
  self.met = false
  self.fx.clear()
  self.traces.clear()
}

///|
impl @kit.Game for TowerDefense with fn step(self, frame) {
  self.fx.step()
  self.traces.step()
  self.notice.step()
  let frame = self.cutscenes.step(frame)
  if self.cutscenes.is_playing() {
    return
  }
  match self.screen.current() {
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
        if !self.met && self.arriving() is Some(general) {
          self.cutscenes.play(self.meet_general(general))
        }
      } else {
        self.ended += 1
        if self.ended > 70 {
          self.screen.show(Over)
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
        self.notice.say(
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
        let (x, y) = board.point(tower.center())
        self.fx.burst(x, y, ui.gold, count=14)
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
  let (bx, by) = board.place(x, y)
  let (column, row) = board.cell_at(x, y)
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
    self.notice.refuse(problem)
    return
  }
  let helped = world.gold < kind.stats(1).cost
  world.build(kind, column, row) |> ignore
  if helped {
    self.notice.say("足りない分を救援費で補いました。")
  }
  if !self.tried.contains(kind) {
    self.tried.push(kind)
  }
  let (sx, sy) = board.center(column, row)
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
    if event is Fired(kind, from, to) {
      self.traces.add({ kind, from, to, })
      // One sound a step is enough for a volley.
      if !shot {
        shot = true
        match kind {
          Bow => @kit.play(Shoot)
          Cannon => @kit.play(Hit, pitch=0.6)
          Frost => @kit.play(Shoot, pitch=1.8)
        }
      }
    } else {
      self.show_event(event)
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
fn TowerDefense::show_event(self : TowerDefense, event : @sim.Event) -> Unit {
  let fx = self.fx
  // The middle of the board, for news about the whole wave.
  let (mx, my) = (368.0, 250.0)
  match event {
    Fired(_, _, _) => ()
    Hurt(at, damage) =>
      if damage >= 10 {
        let (x, y) = board.point(at)
        fx.pop(x, y - 22.0, damage.to_string(), ui.ink)
      }
    Killed(at, kind) => {
      let (x, y) = board.point(at)
      fx.burst(x, y, enemy_color(kind), count=9)
      fx.pop(x, y - 6.0, "+\{kind.stats().bounty}", ui.gold)
      @kit.play(Coin, pitch=0.8)
    }
    Leaked(harm) => {
      let (x, y) = board.point(@sim.road_point(@sim.road_length))
      fx.pop(x - 20.0, y - 40.0, "耐久 -\{harm}", ui.bad)
      fx.shake(9.0)
      @kit.play(Hurt)
    }
    Called(wave) => fx.pop(mx, my, "第\{wave}波", ui.gold, size=3.0)
    Cleared(earned, _) => {
      fx.pop(mx, my, "防衛成功 +\{earned}", ui.good, size=2.0)
      @kit.play(LevelUp)
    }
    Boulder(at) => {
      let (x, y) = board.point(at)
      fx.burst(x, y, 0xc9b79c, count=30, speed=5.0)
      fx.shake(12.0)
      @kit.play(Hit, pitch=0.4)
    }
  }
}

///|
impl @kit.Game for TowerDefense with fn snapshot(self) {
  let screen = self.screen.id()
  "{\"screen\":\"\{screen}\",\"world\":\{self.world.snapshot()}}"
}
