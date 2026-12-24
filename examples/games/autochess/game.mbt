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
/// What the detail panel describes when nothing is under the pointer.
priv enum Pin {
  Nothing
  Foe(Int32)
}

///|
priv struct Autochess {
  mut campaign : @sim.Campaign
  screen : @scene_flow.SceneState[Screen]
  /// Id of the unit picked up, or -1.
  mut held : Int32
  /// The spot the pointer went down on, while it is down.
  mut grab : String
  /// Whether this very press picked the unit up.
  mut fresh : Bool
  mut grab_x : Double
  mut grab_y : Double
  mut dragging : Bool
  /// Spot under the pointer, for descriptions and previews.
  mut hover : String
  mut pin : Pin
  /// The rule being introduced, and those already introduced in earlier runs.
  mut news : @sim.Feature?
  known : Array[@sim.Feature]
  mut aiming : @sim.Order?
  /// Battle steps per frame.
  mut speed : Int32
  mut frame : Int32
  /// Runs started, so a retry meets other enemies and shops.
  mut runs : Int32
  notice : @kit.Notice
  /// Frames since the battle ended, to let the last blow be seen.
  mut ended : Int32
  /// Why the last battle was lost, kept for the final summary.
  mut clues : Array[@sim.Clue]
  fx : @kit.Fx
  /// Frames until the next blow may be heard; a melee would drone otherwise.
  mut hit_sound : Int32
  /// Which side of the fighter the last number went to.
  mut pop_right : Bool
}

///|
let board : @kit.Board = {
  x: 8.0,
  y: 42.0,
  cell: 64.0,
  columns: @sim.grid.columns,
  rows: @sim.grid.rows,
}

///|
let bench : @kit.Board = {
  x: 72.0,
  y: 304.0,
  cell: 56.0,
  columns: @sim.bench_size,
  rows: 1,
}

///|
/// Frames between the end of a battle and its report.
let report_delay : Int32 = 55

///|
fn Autochess::new() -> Autochess {
  {
    campaign: @sim.Campaign::new(@kit.host_seed()),
    screen: @scene_flow.SceneState::new(@flow.definition(), Title, Screen::id),
    held: -1,
    grab: "",
    fresh: false,
    grab_x: 0.0,
    grab_y: 0.0,
    dragging: false,
    hover: "",
    pin: Nothing,
    news: None,
    known: [],
    aiming: None,
    speed: 1,
    frame: 0,
    runs: 0,
    notice: @kit.Notice::new(ticks=170),
    ended: 0,
    clues: [],
    fx: @kit.Fx::new(),
    hit_sound: 0,
    pop_right: false,
  }
}

///|
fn Autochess::restart(self : Autochess) -> Unit {
  self.campaign = @sim.Campaign::new(@kit.host_seed() + self.runs)
  self.runs += 1
  self.screen.show(Play)
  self.put_down()
  self.news = None
  self.aiming = None
  self.notice.clear()
  self.ended = 0
  self.clues = []
  self.fx.clear()
  @kit.play(Start)
}

///|
impl @kit.Game for Autochess with fn step(self, frame) {
  self.frame += 1
  self.hover = frame.hover
  self.fx.step()
  self.notice.step()
  match self.screen.current() {
    Title => if frame.click == "start" { self.restart() }
    Over => if frame.click == "retry" { self.restart() }
    Play =>
      match self.campaign.phase {
        Prepare => self.prepare(frame)
        Fight => self.fight(frame)
        Report => self.report(frame)
        Cleared | Fallen => {
          self.screen.show(Over)
          @kit.play(if self.campaign.phase == Cleared { Win } else { Lose })
        }
      }
  }
}

///|
fn Autochess::fight(self : Autochess, frame : @kit.Frame) -> Unit {
  if frame.cancel {
    self.aiming = None
  }
  match frame.click {
    "" => ()
    "speed" => {
      self.speed = match self.speed {
        1 => 2
        2 => 4
        _ => 1
      }
      @kit.play(Tick)
    }
    "bolt" => self.aim(Bolt)
    "ward" => self.aim(Ward)
    id =>
      if self.aiming is Some(order) && read_cell(id) is Some((column, row)) {
        self.give(order, @sim.grid.cell(column, row))
      }
  }
  // Aiming slows the battle down so a finger can hit what the eye picked.
  let steps = if self.aiming is Some(_) {
    (self.frame % 5 == 0).to_int()
  } else {
    self.speed
  }
  for _ in 0..<steps {
    self.campaign.step()
    self.react()
  }
  if self.campaign.phase == Report {
    self.show_outcome()
  }
}

///|
fn Autochess::show_outcome(self : Autochess) -> Unit {
  self.aiming = None
  self.ended = 0
  let won = self.campaign.harm == 0
  if !won {
    self.clues = self.campaign.clues()
    self.fx.shake(8.0)
  }
  let (x, y) = board.point((4.0, 2.0))
  let (text, color) = if won {
    ("勝ち", @kit.gold)
  } else {
    ("負け", @kit.bad)
  }
  self.fx.pop(x, y, text, color, size=3.0)
  @kit.play(if won { LevelUp } else { Hurt })
}

///|
fn Autochess::aim(self : Autochess, order : @sim.Order) -> Unit {
  self.aiming = if self.aiming == Some(order) { None } else { Some(order) }
  @kit.play(Tick)
}

///|
/// Give the order aimed at a cell. It stays in hand when it would reach nobody.
fn Autochess::give(self : Autochess, order : @sim.Order, cell : Int32) -> Unit {
  guard self.campaign.battle is Some(battle) else { return }
  if battle.command(order, cell) {
    self.aiming = None
    return
  }
  self.notice.refuse(
    match order {
      Bolt =>
        "そこには敵がいません。敵を囲む位置を選びます。"
      Ward =>
        "そこには味方がいません。味方を囲む位置を選びます。"
    },
  )
}

///|
fn Autochess::report(self : Autochess, frame : @kit.Frame) -> Unit {
  self.ended += 1
  match frame.click {
    "proceed" => {
      let before = self.campaign.gold
      self.campaign.proceed()
      if self.campaign.phase == Prepare {
        self.arrive()
        self.pop_gold(self.campaign.gold - before)
        @kit.play(Coin)
      }
    }
    "rematch" =>
      if self.campaign.rematch() {
        self.arrive()
        self.notice.say(
          "同じ敵ともう一度戦います。兵の位置を変えてみましょう。",
        )
        @kit.play(Start)
      }
    _ => ()
  }
}

///|
/// Gold received, beside the purse.
fn Autochess::pop_gold(self : Autochess, amount : Int32) -> Unit {
  self.fx.pop(212.0, 32.0, "+\{amount}金", @kit.gold)
}

///|
/// Start a preparation: put everything down and introduce what is new.
fn Autochess::arrive(self : Autochess) -> Unit {
  self.put_down()
  self.fx.clear()
  for feature in @sim.features {
    if feature.opens_at() == self.campaign.round &&
      !self.known.contains(feature) {
      self.known.push(feature)
      self.news = Some(feature)
    }
  }
}

///|
/// A number over a fighter. Numbers take turns on its left and right, so quick
/// blows stay readable, and those of the top row start low enough to stay off
/// the status line above the board.
fn Autochess::pop_number(
  self : Autochess,
  x : Double,
  y : Double,
  text : String,
  color : Int32,
) -> Unit {
  self.pop_right = !self.pop_right
  let side = if self.pop_right { 20.0 } else { -20.0 }
  self.fx.pop(x + side, (y - 26.0).max(board.y + 34.0), text, color)
}

///|
/// Turn what happened in the rules into sound and effects.
fn Autochess::react(self : Autochess) -> Unit {
  guard self.campaign.battle is Some(battle) else { return }
  if self.hit_sound > 0 {
    self.hit_sound -= 1
  }
  for event in battle.events {
    match event {
      Struck(id, amount, kind) =>
        self.show_strike(battle.fighters[id], amount, kind)
      Mended(id, amount) =>
        if amount > 0 {
          let (x, y) = board.point(battle.fighters[id].position())
          self.pop_number(x, y, "+\{amount}", @kit.good)
        }
      Fell(id) => {
        let fighter = battle.fighters[id]
        let (x, y) = board.point(fighter.position())
        self.fx.burst(x, y, kind_color(fighter.kind), count=16, speed=3.2)
        @kit.play(if fighter.side == Ours { Hurt } else { Coin }, pitch=0.8)
      }
      Landed(kind, cell) => self.show_landing(kind, cell)
      Leapt(_) => @kit.play(Shoot, pitch=1.6)
      Ordered(order, cell) => self.show_order(order, cell)
    }
  }
  battle.events.clear()
}

///|
fn Autochess::show_strike(
  self : Autochess,
  fighter : @sim.Fighter,
  amount : Int32,
  kind : @sim.Kind,
) -> Unit {
  let ours = fighter.side == Ours
  // Small quick blows would bury the ones worth reading.
  if amount >= 18 {
    let (x, y) = board.point(fighter.position())
    let color = if ours { @kit.bad } else { @kit.ink }
    self.pop_number(x, y, amount.to_string(), color)
  }
  if self.hit_sound == 0 {
    self.hit_sound = 7
    if kind.is_ranged() {
      @kit.play(Shoot, pitch=if ours { 0.7 } else { 1.0 })
    } else {
      @kit.play(Hit, pitch=if ours { 0.8 } else { 1.2 })
    }
  }
}

///|
/// The mark a blow leaves where it was aimed.
fn Autochess::show_landing(
  self : Autochess,
  kind : @sim.Kind,
  cell : Int32,
) -> Unit {
  let (x, y) = cell_center(cell)
  match kind {
    Flame => {
      self.fx.burst(x, y, @kit.orange, count=22, speed=4.0)
      self.fx.shake(3.0)
    }
    Cannon => {
      for hit in kind.blast(cell) {
        let (x, y) = cell_center(hit)
        self.fx.burst(x, y, 0xc9b79c, count=3)
      }
      self.fx.shake(4.0)
    }
    Frost => self.fx.burst(x, y, ice, count=16)
    Warlord => {
      self.fx.burst(x, y, @kit.bad, count=34, speed=6.0)
      self.fx.shake(10.0)
      @kit.play(Hit, pitch=0.4)
    }
    _ => ()
  }
}

///|
fn Autochess::show_order(
  self : Autochess,
  order : @sim.Order,
  cell : Int32,
) -> Unit {
  let (x, y) = cell_center(cell)
  match order {
    Bolt => {
      self.fx.burst(x, y, @kit.gold, count=44, speed=6.0)
      self.fx.shake(12.0)
      @kit.play(Hit, pitch=0.4)
    }
    Ward => {
      self.fx.burst(x, y, @kit.good, count=30, speed=4.0)
      @kit.play(LevelUp)
    }
  }
}

///|
impl @kit.Game for Autochess with fn snapshot(self) {
  let screen = match self.screen.current() {
    Title => "title"
    Play => if self.news is Some(_) { "news" } else { "play" }
    Over => "over"
  }
  "{\"screen\":\"\{screen}\",\"campaign\":\{self.campaign.snapshot()}}"
}

///|
/// Center of a cell of the board on screen.
fn cell_center(cell : Int32) -> (Double, Double) {
  let (column, row) = @sim.grid.place(cell)
  board.center(column, row)
}

///|
fn cell_id(column : Int32, row : Int32) -> String {
  "cell_\{column}_\{row}"
}

///|
fn read_cell(id : String) -> (Int32, Int32)? {
  match @kit.spot_numbers(id, "cell_") {
    [column, row] => Some((column, row))
    _ => None
  }
}
