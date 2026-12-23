///|
priv enum Screen {
  Title
  /// A new rule is on screen; the battle waits.
  Teach
  Play
  Over
}

///|
/// A streak from the shield line to the room a shell got through to.
priv struct Streak {
  from : (Double, Double)
  to : (Double, Double)
  color : Int32
  mut age : Int32
}

///|
priv struct ShipGame {
  mut seed : Int32
  mut voyage : @sim.Voyage
  mut screen : Screen
  mut paused : Bool
  mut fast : Bool
  /// Index of the sailor waiting for an order, or -1.
  mut hand : Int32
  /// Row chosen on the chart.
  mut way : Int32
  mut notice : String
  mut notice_ticks : Int32
  /// The notice is a refusal or bad news.
  mut warning : Bool
  /// Steps since the battle was decided, to let the last moment be seen.
  mut ended : Int32
  fx : @kit.Fx
  streaks : Array[Streak]
  /// Steps left of each shield's ripple: ours, then theirs.
  ripples : Array[Int32]
  /// Labels shown lately, and the steps until they count as gone.
  mut labels : Int32
  mut label_ticks : Int32
}

///|
fn ShipGame::new(seed : Int32) -> ShipGame {
  {
    seed,
    voyage: @sim.Voyage::new(seed),
    screen: Title,
    paused: false,
    fast: false,
    hand: -1,
    way: 0,
    notice: "",
    notice_ticks: 0,
    warning: false,
    ended: 0,
    fx: @kit.Fx::new(),
    streaks: [],
    ripples: [0, 0],
    labels: 0,
    label_ticks: 0,
  }
}

///|
/// Begin at the first battle: there is only one way to it, so the chart would
/// ask nothing.
fn ShipGame::restart(self : ShipGame) -> Unit {
  self.voyage = @sim.Voyage::new(self.seed)
  self.screen = Play
  self.fx.clear()
  self.sail(0)
}

///|
/// Replace the hint for two seconds, for refusals and one-time news.
fn ShipGame::say(
  self : ShipGame,
  text : String,
  warning~ : Bool = false,
) -> Unit {
  self.notice = text
  self.notice_ticks = 130
  self.warning = warning
}

///|
fn ShipGame::refuse(self : ShipGame, text : String) -> Unit {
  self.say(text, warning=true)
  @kit.play(Deny)
}

///|
fn ShipGame::knows_crew(self : ShipGame) -> Bool {
  self.voyage.column >= @sim.crew_column
}

///|
fn ShipGame::knows_power(self : ShipGame) -> Bool {
  self.voyage.shares_power()
}

///|
/// The battle stands still until the first target is chosen, so a new enemy can
/// be read in peace.
fn ShipGame::stopped(self : ShipGame) -> Bool {
  match self.voyage.battle {
    Some(battle) => self.paused || battle.target is None
    None => true
  }
}

///|
impl @kit.Game for ShipGame with fn step(self, frame) {
  self.fx.step()
  for streak in self.streaks {
    streak.age += 1
  }
  self.streaks.retain(streak => streak.age < 12)
  for i in 0..<self.ripples.length() {
    self.ripples[i] = (self.ripples[i] - 1).max(0)
  }
  if self.notice_ticks > 0 {
    self.notice_ticks -= 1
  }
  if self.label_ticks > 0 {
    self.label_ticks -= 1
  } else {
    self.labels = 0
  }
  match self.screen {
    Title => if frame.click == "start" { self.restart() }
    Teach =>
      if frame.click == "ready" {
        self.screen = Play
        @kit.play(Start)
      }
    Over =>
      if frame.click == "retry" {
        self.seed += 1
        self.restart()
      }
    Play =>
      match self.voyage.stage {
        Fight => self.step_battle(frame)
        Chart => self.act_chart(frame)
        Choose => self.act_deals(frame)
        News =>
          if frame.click == "depart" {
            self.voyage.depart() |> ignore
            self.open_chart()
            @kit.play(Tick)
          }
        Trade => self.act_market(frame)
        Arrived | Sunk => self.screen = Over
      }
  }
}

///|
fn ShipGame::open_chart(self : ShipGame) -> Unit {
  self.way = self.voyage.ways().get(0).unwrap_or(0)
}

///|
fn ShipGame::sail(self : ShipGame, row : Int32) -> Unit {
  if !self.voyage.sail(row) {
    return
  }
  self.notice_ticks = 0
  if self.voyage.stage == Fight {
    self.open_battle()
    if lesson(self.voyage.column) is Some(_) {
      self.screen = Teach
    }
  }
  @kit.play(Start)
}

///|
fn ShipGame::open_battle(self : ShipGame) -> Unit {
  self.paused = false
  self.hand = -1
  self.ended = 0
  self.streaks.clear()
  self.fx.clear()
}

///|
fn ShipGame::act_chart(self : ShipGame, frame : @kit.Frame) -> Unit {
  let ways = self.voyage.ways()
  if frame.step_direction() is Some((_, dy)) && dy != 0 {
    let at = ways.search(self.way).unwrap_or(0)
    self.way = ways[(at + dy + ways.length()) % ways.length()]
    @kit.play(Tick)
  }
  if frame.click == "sail" {
    self.sail(self.way)
    return
  }
  for row in ways {
    if frame.click == way_id(row) {
      self.way = row
      @kit.play(Tick)
    }
  }
}

///|
fn ShipGame::act_deals(self : ShipGame, frame : @kit.Frame) -> Unit {
  guard self.voyage.page is Some(page) else { return }
  for i, deal in page.deals {
    if frame.click == deal_id(i) {
      let problem = self.voyage.deal_problem(deal)
      if problem != "" {
        self.refuse(problem)
        return
      }
      self.voyage.choose(i) |> ignore
      // A certain result was on the button already; only luck needs a page.
      if self.voyage.stage == News && deal.chances.length() == 1 {
        if self.voyage.news.length() > 0 {
          self.say(self.gains_text(self.voyage.news) + "。")
        }
        self.voyage.depart() |> ignore
        self.open_chart()
      }
      if self.voyage.stage == Fight {
        self.open_battle()
        @kit.play(Start)
      } else if self.voyage.news.iter().any(gain => gain is Hull(n) && n < 0) {
        self.fx.shake(8.0)
        @kit.play(Hurt)
      } else {
        @kit.play(Coin)
      }
      return
    }
  }
}

///|
fn ShipGame::act_market(self : ShipGame, frame : @kit.Frame) -> Unit {
  if frame.click == "depart" {
    self.voyage.depart() |> ignore
    self.open_chart()
    @kit.play(Tick)
    return
  }
  for i, ware in self.voyage.wares.copy() {
    if frame.click == ware_id(i) {
      let problem = self.voyage.buy_problem(ware)
      if problem != "" {
        self.refuse(problem)
      } else {
        self.voyage.buy(ware) |> ignore
        self.say(ware_name(ware) + "。" + self.ware_effect(ware) + "。")
        @kit.play(Coin)
      }
      return
    }
  }
  for i, gun in self.voyage.ship.guns.copy() {
    if frame.click == sell_id(i) {
      let problem = self.voyage.sell_problem(i)
      if problem != "" {
        self.refuse(problem)
      } else {
        self.voyage.sell(i) |> ignore
        self.say(
          gun_name(gun.kind) +
          "を金貨 \{gun.kind.resale()} 枚で売りました。",
        )
        @kit.play(Coin)
      }
      return
    }
  }
}

///|
fn way_id(row : Int32) -> String {
  "way_\{row}"
}

///|
fn deal_id(index : Int32) -> String {
  "deal_\{index}"
}

///|
fn ware_id(index : Int32) -> String {
  "ware_\{index}"
}

///|
fn sell_id(index : Int32) -> String {
  "sell_\{index}"
}

///|
impl @kit.Game for ShipGame with fn snapshot(self) {
  let screen = match self.screen {
    Title => "title"
    Teach => "teach"
    Play => "play"
    Over => "over"
  }
  "{\"screen\":\"\{screen}\",\"paused\":\{self.paused},\"voyage\":\{self.voyage.snapshot()}}"
}
