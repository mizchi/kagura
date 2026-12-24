///|
#derive(Eq)
priv enum Screen {
  Title
  Play
  /// Between two orders: what was earned and what comes next.
  Brief
  Over
}

///|
/// Its name in `flow/definition.mbt`.
fn Screen::id(self : Screen) -> String {
  match self {
    Title => "title"
    Play => "play"
    Brief => "brief"
    Over => "over"
  }
}

///|
/// What a click on a free cell does. Tracing always lays belts, except with
/// `Take`.
#derive(Eq)
priv enum Tool {
  Look
  Lay
  Build(@sim.Kind)
  Take
}

///|
priv struct Factory {
  mut world : @sim.World
  screen : @scene_flow.SceneState[Screen]
  mut tool : Tool
  /// Direction of the next belt or machine.
  mut hand : Int32
  /// The machine or belt shown in the side panel.
  mut chosen : (Int32, Int32)?
  /// Cells traced since the button went down; empty when it is up.
  path : Array[(Int32, Int32)]
  mut paused : Bool
  mut fast : Bool
  notice : @kit.Notice
  /// Steps since the order or the game ended, to let the moment be seen.
  mut ended : Int32
  mut quiet : Int32
  fx : @kit.Fx
}

///|
let board : @kit.Board = {
  x: 8.0,
  y: 48.0,
  cell: 36.0,
  columns: @sim.grid.columns,
  rows: @sim.grid.rows,
}

///|
fn Factory::new() -> Factory {
  let world = @sim.World::new(@kit.host_seed())
  {
    world,
    screen: @scene_flow.SceneState::new(@flow.definition(), Title, Screen::id),
    tool: Lay,
    hand: world.home(),
    chosen: None,
    path: [],
    paused: false,
    fast: false,
    notice: @kit.Notice::new(ticks=150),
    ended: 0,
    quiet: 0,
    fx: @kit.Fx::new(),
  }
}

///|
fn Factory::restart(self : Factory) -> Unit {
  self.world = @sim.World::new(@kit.host_seed())
  self.hand = self.world.home()
  self.chosen = None
  self.fast = false
  self.fx.clear()
  self.begin(Lay)
}

///|
fn Factory::begin(self : Factory, tool : Tool) -> Unit {
  self.screen.show(Play)
  self.tool = tool
  self.paused = false
  self.path.clear()
  self.notice.clear()
  self.ended = 0
  @kit.play(Start)
}

///|
impl @kit.Game for Factory with fn step(self, frame) {
  self.fx.step()
  self.notice.step()
  if self.quiet > 0 {
    self.quiet -= 1
  }
  match self.screen.current() {
    Title => if frame.click == "start" { self.restart() }
    Brief =>
      if frame.click == "accept" {
        self.world.next_order()
        self.begin(
          match lesson_kind(self.world.order) {
            Some(kind) => Build(kind)
            None => Lay
          },
        )
      }
    Over =>
      match frame.click {
        "retry" => self.restart()
        "next" => {
          self.world.retry_order()
          self.begin(Lay)
        }
        _ => ()
      }
    Play => {
      self.play(frame)
      self.react()
    }
  }
}

///|
fn Factory::play(self : Factory, frame : @kit.Frame) -> Unit {
  let world = self.world
  if world.status == Playing {
    self.act(frame)
    if !self.paused {
      for _ in 0..<(if self.fast { 4 } else { 1 }) {
        world.step()
      }
    }
    return
  }
  self.path.clear()
  self.ended += 1
  if self.ended > 70 {
    self.screen.show(if world.status == Between { Brief } else { Over })
  }
}

///|
fn Factory::chosen_machine(self : Factory) -> @sim.Machine? {
  if self.chosen is Some(at) && self.world.cell(at.0, at.1) is Works(machine) {
    Some(machine)
  } else {
    None
  }
}

///|
/// Turn what happened in the rules into sound and effects.
fn Factory::react(self : Factory) -> Unit {
  let world = self.world
  let (dx, dy) = depot_center(world)
  for event in world.events {
    match event {
      Delivered(item, wanted) =>
        if self.quiet == 0 {
          self.quiet = 14
          if wanted {
            self.fx.burst(dx, dy, @kit.good, count=6)
            self.fx.pop(
              dx,
              dy - 34.0,
              "\{world.delivered}/\{world.current().count}",
              @kit.good,
            )
            @kit.play(Coin)
          } else {
            self.fx.pop(dx, dy - 34.0, "+\{item.price()}", @kit.gold)
          }
        }
      Unlocked(kind) => {
        self.notice.say(
          "最初の1個が届きました。「\{kind.name()}」が使えます。鉱石の上に増やすと、届く速さが上がります。",
          ticks=420,
        )
        @kit.play(LevelUp)
      }
      Filled => {
        self.fx.pop(368.0, 240.0, "注文達成", @kit.gold, size=3.0)
        self.fx.burst(dx, dy, @kit.gold, count=40, speed=4.5)
        @kit.play(if world.status == Won { Win } else { LevelUp })
      }
      Missed(trust) => {
        self.fx.pop(368.0, 240.0, "期限切れ", @kit.bad, size=3.0)
        self.fx.shake(9.0)
        if trust > 0 {
          self.notice.say(
            "期限に間に合わず、信用が1減りました。期限は \{@sim.extension}秒 のびます。",
            ticks=300,
          )
          @kit.play(Hurt)
        } else {
          @kit.play(Lose)
        }
      }
    }
  }
  world.events.clear()
}

///|
impl @kit.Game for Factory with fn snapshot(self) {
  let screen = self.screen.id()
  let tool = match self.tool {
    Look => "look"
    Lay => "lay"
    Take => "take"
    Build(kind) => build_id(kind)
  }
  "{\"screen\":\"\{screen}\",\"tool\":\"\{tool}\",\"paused\":\{self.paused},\"world\":\{self.world.snapshot()}}"
}

///|
/// The middle of the four cells of the depot.
fn depot_center(world : @sim.World) -> (Double, Double) {
  let (x, y) = world.site.depot
  board.corner(x + 1, y + 1)
}
