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
  mut screen : Screen
  mut tool : Tool
  /// Direction of the next belt or machine.
  mut hand : Int32
  /// The machine or belt shown in the side panel.
  mut chosen : (Int32, Int32)?
  /// Cells traced since the button went down; empty when it is up.
  path : Array[(Int32, Int32)]
  mut paused : Bool
  mut fast : Bool
  mut notice : String
  mut notice_ticks : Int32
  /// Steps since the order or the game ended, to let the moment be seen.
  mut ended : Int32
  mut quiet : Int32
  fx : @kit.Fx
}

///|
let cell : Double = 36.0

///|
let board_x : Double = 8.0

///|
let board_y : Double = 48.0

///|
fn Factory::new() -> Factory {
  let world = @sim.World::new(@kit.host_seed())
  {
    world,
    screen: Title,
    tool: Lay,
    hand: world.home(),
    chosen: None,
    path: [],
    paused: false,
    fast: false,
    notice: "",
    notice_ticks: 0,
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
  self.screen = Play
  self.tool = tool
  self.paused = false
  self.path.clear()
  self.notice_ticks = 0
  self.ended = 0
  @kit.play(Start)
}

///|
/// Replace the hint for two seconds, for refusals and one-time news.
fn Factory::say(self : Factory, text : String) -> Unit {
  self.notice = text
  self.notice_ticks = 150
}

///|
fn Factory::refuse(self : Factory, text : String) -> Unit {
  self.say(text)
  @kit.play(Deny)
}

///|
impl @kit.Game for Factory with fn step(self, frame) {
  self.fx.step()
  if self.notice_ticks > 0 {
    self.notice_ticks -= 1
  }
  if self.quiet > 0 {
    self.quiet -= 1
  }
  match self.screen {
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
      if self.world.status == Playing {
        self.act(frame)
        if !self.paused {
          for _ in 0..<(if self.fast { 4 } else { 1 }) {
            self.world.step()
          }
        }
      } else {
        self.path.clear()
        self.ended += 1
        if self.ended > 70 {
          self.screen = if self.world.status == Between { Brief } else { Over }
        }
      }
      self.react()
    }
  }
}

///|
/// The board cell under a point.
fn pick(x : Double, y : Double) -> (Int32, Int32)? {
  let column = ((x - board_x) / cell).floor().to_int()
  let row = ((y - board_y) / cell).floor().to_int()
  if @sim.inside(column, row) {
    Some((column, row))
  } else {
    None
  }
}

///|
/// The player's part of a step.
fn Factory::act(self : Factory, frame : @kit.Frame) -> Unit {
  let over = if frame.hover.has_prefix("c_") {
    pick(frame.x, frame.y)
  } else {
    None
  }
  if frame.cancel {
    if self.path.length() > 0 {
      self.path.clear()
    } else if over is Some(at) && !frame.key(Escape) && self.take(at.0, at.1) {
      ()
    } else {
      self.tool = Look
      self.chosen = None
    }
    return
  }
  if frame.click.has_prefix("c_") {
    if over is Some(at) {
      self.path.clear()
      self.path.push(at)
    }
  } else if frame.click != "" {
    self.press(frame, over)
  }
  if self.path.length() == 0 {
    return
  }
  if pick(frame.x, frame.y) is Some(at) {
    if self.tool == Take {
      self.take(at.0, at.1) |> ignore
    } else {
      self.world.stretch(self.path, at)
    }
  }
  if !frame.down {
    self.release()
  }
}

///|
/// The button went up: what was traced becomes a belt, or a click.
fn Factory::release(self : Factory) -> Unit {
  let path = self.path.copy()
  self.path.clear()
  if self.tool == Take {
    return
  }
  let last = path[path.length() - 1]
  // A click that slips into the next cell while placing a machine is still a
  // click.
  let slipped = self.tool is Build(_) &&
    path.length() == 2 &&
    path.iter().all(at => self.world.cell(at.0, at.1) is Free)
  if path.length() == 1 || slipped {
    self.click_cell(last.0, last.1)
    return
  }
  let problem = self.world.lay(path)
  if problem != "" {
    self.refuse(problem)
    return
  }
  self.chosen = None
  self.notice_ticks = 0
  for at in path {
    let (x, y) = center(at.0, at.1)
    self.fx.burst(x, y, 0xc9d3e6, count=2, speed=1.2)
  }
  @kit.play(Place)
}

///|
fn Factory::click_cell(self : Factory, x : Int32, y : Int32) -> Unit {
  let here = self.world.cell(x, y)
  let (px, py) = center(x, y)
  match (self.tool, here) {
    (Build(kind), Free | Line(_)) => {
      let onto_belt = here is Line(_)
      let problem = self.world.place(kind, x, y, self.hand)
      if problem != "" {
        self.refuse(problem)
        return
      }
      self.chosen = Some((x, y))
      self.notice_ticks = 0
      self.fx.burst(px, py, kind_color(kind), count=12)
      @kit.play(Place)
      if onto_belt {
        self.say(
          "ベルトの途中に入れました。流れてきた品物を受け取り、同じ向きへ出します。",
        )
      }
      if self.world.money < self.world.place_cost(kind) {
        self.tool = Lay
      }
    }
    (_, Works(_) | Line(_)) => {
      self.chosen = Some((x, y))
      @kit.play(Tick)
    }
    (_, Depot) =>
      self.say(
        "納品所です。注文の品は注文に数え、ほかの品も売れて資金になります。",
      )
    (Lay, Free) => {
      let problem = self.world.place_belt(x, y, self.hand)
      if problem != "" {
        self.refuse(problem)
        return
      }
      self.chosen = None
      @kit.play(Place)
    }
    (_, Free) => self.chosen = None
  }
}

///|
/// Remove what stands on a cell. False when there is nothing.
fn Factory::take(self : Factory, x : Int32, y : Int32) -> Bool {
  let back = self.world.remove(x, y)
  if back == 0 {
    return false
  }
  if self.chosen == Some((x, y)) {
    self.chosen = None
  }
  let (px, py) = center(x, y)
  self.fx.burst(px, py, 0x9aa5bd)
  self.fx.pop(px, py - 8.0, "+\{back}", @kit.gold)
  @kit.play(Coin, pitch=0.7)
  true
}

///|
/// A button of the side panel, or its key.
fn Factory::press(
  self : Factory,
  frame : @kit.Frame,
  over : (Int32, Int32)?,
) -> Unit {
  let machine = self.chosen_machine()
  match frame.click {
    "pause" => {
      self.paused = !self.paused
      @kit.play(Tick)
    }
    "fast" => {
      self.fast = !self.fast
      @kit.play(Tick)
    }
    "lay" => self.hold(Lay)
    "take" =>
      if over is Some(at) && self.take(at.0, at.1) {
        ()
      } else {
        self.hold(Take)
      }
    "turn" => self.turn(over)
    "remove" => if self.chosen is Some(at) { self.take(at.0, at.1) |> ignore }
    "clear" =>
      if self.chosen is Some(at) && self.world.cell(at.0, at.1) is Line(belt) {
        let count = self.world.clear_line(belt)
        self.say(
          "つながったベルトの上から、\{count}個を取り除きました。",
        )
        @kit.play(Tick)
      }
    "drive" =>
      if machine is Some(machine) {
        if machine.electric {
          self.world.unplug(machine)
          @kit.play(Coin, pitch=0.7)
        } else {
          let problem = self.world.electrify(machine)
          if problem == "" {
            let (x, y) = center(machine.x, machine.y)
            self.fx.burst(x, y, @kit.gold, count=14)
            @kit.play(LevelUp)
          } else {
            self.refuse(problem)
          }
        }
      }
    id => {
      for kind in @sim.kinds {
        if id == build_id(kind) {
          self.hold(Build(kind))
        }
      }
      if machine is Some(machine) {
        for item in @sim.assembled {
          if id == make_id(item) {
            let problem = self.world.set_product(machine, item)
            if problem != "" {
              self.refuse(problem)
            } else {
              @kit.play(Tick)
            }
          }
        }
      }
    }
  }
}

///|
/// Take a tool in hand. Choosing it again keeps it, because an order hands over
/// its new machine already chosen; only removing is switched off that way.
fn Factory::hold(self : Factory, tool : Tool) -> Unit {
  self.tool = if tool == Take && self.tool == Take { Lay } else { tool }
  self.chosen = None
  @kit.play(Tick)
}

///|
/// Turn what the pointer is on, else the next piece, else what is selected.
fn Factory::turn(self : Factory, over : (Int32, Int32)?) -> Unit {
  let target = match over {
    Some(at) if !(self.world.cell(at.0, at.1) is Free) => Some(at)
    Some(_) if self.tool is (Lay | Build(_)) => None
    _ => self.chosen
  }
  match target {
    Some(at) =>
      if !self.world.rotate(at.0, at.1) {
        self.refuse("これには向きがありません。")
        return
      }
    None => self.hand = (self.hand + 1) % 4
  }
  @kit.play(Tick)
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
        self.say(
          "最初の1個が届きました。「\{kind.name()}」が使えます。鉱石の上に増やすと、届く速さが上がります。",
        )
        self.notice_ticks = 420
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
          self.say(
            "期限に間に合わず、信用が1減りました。期限は \{@sim.extension}秒 のびます。",
          )
          self.notice_ticks = 300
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
  let screen = match self.screen {
    Title => "title"
    Play => "play"
    Brief => "brief"
    Over => "over"
  }
  let tool = match self.tool {
    Look => "look"
    Lay => "lay"
    Take => "take"
    Build(kind) => build_id(kind)
  }
  "{\"screen\":\"\{screen}\",\"tool\":\"\{tool}\",\"paused\":\{self.paused},\"world\":\{self.world.snapshot()}}"
}

///|
fn center(x : Int32, y : Int32) -> (Double, Double) {
  (
    board_x + (x.to_double() + 0.5) * cell,
    board_y + (y.to_double() + 0.5) * cell,
  )
}

///|
fn depot_center(world : @sim.World) -> (Double, Double) {
  let (x, y) = center(world.site.depot.0, world.site.depot.1)
  (x + cell / 2.0, y + cell / 2.0)
}
