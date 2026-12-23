///|
#derive(Eq)
priv enum Screen {
  Title
  Play
  Over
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
  mut screen : Screen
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
  mut notice : String
  mut notice_ticks : Int32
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
let cell : Double = 64.0

///|
let board_x : Double = 8.0

///|
let board_y : Double = 42.0

///|
let bench_x : Double = 72.0

///|
let bench_y : Double = 304.0

///|
let bench_cell : Double = 56.0

///|
/// Frames between the end of a battle and its report.
let report_delay : Int32 = 55

///|
fn Autochess::new() -> Autochess {
  {
    campaign: @sim.Campaign::new(@kit.host_seed()),
    screen: Title,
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
    notice: "",
    notice_ticks: 0,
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
  self.screen = Play
  self.held = -1
  self.grab = ""
  self.pin = Nothing
  self.news = None
  self.aiming = None
  self.notice_ticks = 0
  self.ended = 0
  self.clues = []
  self.fx.clear()
  @kit.play(Start)
}

///|
/// Replace the hint for a while, for refusals and one-time news.
fn Autochess::say(self : Autochess, text : String) -> Unit {
  self.notice = text
  self.notice_ticks = 170
}

///|
fn Autochess::refuse(self : Autochess, text : String) -> Unit {
  self.say(text)
  @kit.play(Deny)
}

///|
impl @kit.Game for Autochess with fn step(self, frame) {
  self.frame += 1
  self.hover = frame.hover
  self.fx.step()
  if self.notice_ticks > 0 {
    self.notice_ticks -= 1
  }
  match self.screen {
    Title => if frame.click == "start" { self.restart() }
    Over => if frame.click == "retry" { self.restart() }
    Play =>
      match self.campaign.phase {
        Prepare => self.prepare(frame)
        Fight => self.fight(frame)
        Report => self.report(frame)
        Cleared | Fallen => {
          self.screen = Over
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
        guard self.campaign.battle is Some(battle) else { return }
        if battle.command(order, column, row) {
          self.aiming = None
        } else {
          self.refuse(
            match order {
              Bolt =>
                "そこには敵がいません。敵を囲む位置を選びます。"
              Ward =>
                "そこには味方がいません。味方を囲む位置を選びます。"
            },
          )
        }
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
    self.aiming = None
    self.ended = 0
    let won = self.campaign.harm == 0
    if !won {
      self.clues = self.campaign.clues()
      self.fx.shake(8.0)
    }
    self.fx.pop(
      board_x + cell * 4.0,
      board_y + cell * 2.0,
      if won {
        "勝ち"
      } else {
        "負け"
      },
      if won {
        @kit.gold
      } else {
        @kit.bad
      },
      size=3.0,
    )
    @kit.play(if won { LevelUp } else { Hurt })
  }
}

///|
fn Autochess::aim(self : Autochess, order : @sim.Order) -> Unit {
  self.aiming = if self.aiming == Some(order) { None } else { Some(order) }
  @kit.play(Tick)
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
        let gained = self.campaign.gold - before
        self.fx.pop(212.0, 32.0, "+\{gained}金", @kit.gold)
        @kit.play(Coin)
      }
    }
    "rematch" =>
      if self.campaign.rematch() {
        self.arrive()
        self.say(
          "同じ敵ともう一度戦います。兵の位置を変えてみましょう。",
        )
        @kit.play(Start)
      }
    _ => ()
  }
}

///|
/// Start a preparation: put everything down and introduce what is new.
fn Autochess::arrive(self : Autochess) -> Unit {
  self.held = -1
  self.grab = ""
  self.pin = Nothing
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
  let top = board_y + 34.0
  let above = y - 26.0
  self.fx.pop(x + side, if above < top { top } else { above }, text, color)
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
      Struck(id, amount, kind) => {
        let fighter = battle.fighters[id]
        let (x, y) = to_screen(fighter.position())
        let ours = fighter.side == Ours
        // Small quick blows would bury the ones worth reading.
        if amount >= 18 {
          self.pop_number(
            x,
            y,
            amount.to_string(),
            if ours {
              @kit.bad
            } else {
              @kit.ink
            },
          )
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
      Mended(id, amount) =>
        if amount > 0 {
          let (x, y) = to_screen(battle.fighters[id].position())
          self.pop_number(x, y, "+\{amount}", @kit.good)
        }
      Fell(id) => {
        let fighter = battle.fighters[id]
        let (x, y) = to_screen(fighter.position())
        self.fx.burst(x, y, kind_color(fighter.kind), count=16, speed=3.2)
        @kit.play(if fighter.side == Ours { Hurt } else { Coin }, pitch=0.8)
      }
      Landed(kind, column, row) => {
        let at = to_screen((column.to_double(), row.to_double()))
        match kind {
          Flame => {
            self.fx.burst(at.0, at.1, @kit.orange, count=22, speed=4.0)
            self.fx.shake(3.0)
          }
          Cannon => {
            for i in 0..<@sim.columns {
              let (x, y) = to_screen((i.to_double(), row.to_double()))
              self.fx.burst(x, y, 0xc9b79c, count=3)
            }
            self.fx.shake(4.0)
          }
          Frost => self.fx.burst(at.0, at.1, 0x9fe3ff, count=16)
          Warlord => {
            self.fx.burst(at.0, at.1, @kit.bad, count=34, speed=6.0)
            self.fx.shake(10.0)
            @kit.play(Hit, pitch=0.4)
          }
          _ => ()
        }
      }
      Leapt(_) => @kit.play(Shoot, pitch=1.6)
      Ordered(order, column, row) => {
        let (x, y) = to_screen((column.to_double(), row.to_double()))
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
    }
  }
  battle.events.clear()
}

///|
impl @kit.Game for Autochess with fn snapshot(self) {
  let screen = match self.screen {
    Title => "title"
    Play => if self.news is Some(_) { "news" } else { "play" }
    Over => "over"
  }
  "{\"screen\":\"\{screen}\",\"campaign\":\{self.campaign.snapshot()}}"
}

///|
/// Center of a cell given in board units.
fn to_screen(at : (Double, Double)) -> (Double, Double) {
  (board_x + (at.0 + 0.5) * cell, board_y + (at.1 + 0.5) * cell)
}

///|
fn cell_id(column : Int32, row : Int32) -> String {
  "cell_\{column}_\{row}"
}

///|
/// The number after a prefix, for ids such as `bench_3`.
fn read_index(id : String, prefix : String) -> Int32? {
  guard id.has_prefix(prefix) && id.length() == prefix.length() + 1 else {
    return None
  }
  Some(id.code_unit_at(prefix.length()).to_int() - '0')
}

///|
fn read_cell(id : String) -> (Int32, Int32)? {
  guard id.has_prefix("cell_") && id.length() == 8 else { return None }
  Some((id.code_unit_at(5).to_int() - '0', id.code_unit_at(7).to_int() - '0'))
}
