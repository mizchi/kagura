///|
priv enum Screen {
  Title
  /// A new rule is on screen; the battle waits.
  Teach
  Play
  Over
}

///|
/// Its name in `flow/definition.mbt`.
fn Screen::id(self : Screen) -> String {
  match self {
    Title => "title"
    Play => "play"
    Teach => "teach"
    Over => "over"
  }
}

///|
priv struct ShipGame {
  mut seed : Int32
  mut voyage : @sim.Voyage
  screen : @scene_flow.SceneState[Screen]
  mut paused : Bool
  mut fast : Bool
  /// Index of the sailor waiting for an order, or -1.
  mut hand : Int32
  /// Row chosen on the chart.
  mut way : Int32
  notice : @kit.Notice
  /// Steps since the battle was decided, to let the last moment be seen.
  mut ended : Int32
  fx : @kit.Fx
  streaks : @kit.Trails[Streak]
  /// Steps left of each shield's ripple: ours, then theirs.
  ripples : Array[Int32]
  /// Labels shown lately, and the steps until they count as gone.
  mut labels : Int32
  mut label_ticks : Int32
  cutscenes : @kit.Cutscenes[@kit.Camera]
  /// How far away the enemy still is: 0 when it is in place, which it always is
  /// but in the scene that shows it coming.
  mut away : Double
}

///|
fn ShipGame::new(seed : Int32) -> ShipGame {
  {
    seed,
    voyage: @sim.Voyage::new(seed),
    screen: @scene_flow.SceneState::new(@flow.definition(), Title, Screen::id),
    paused: false,
    fast: false,
    hand: -1,
    way: 0,
    notice: @kit.Notice::new(ticks=130),
    ended: 0,
    fx: @kit.Fx::new(),
    streaks: @kit.Trails::new(12),
    ripples: [0, 0],
    labels: 0,
    label_ticks: 0,
    cutscenes: @kit.Cutscenes::new(),
    away: 0.0,
  }
}

///|
/// Begin at the first battle: there is only one way to it, so the chart would
/// ask nothing.
fn ShipGame::restart(self : ShipGame) -> Unit {
  self.voyage = @sim.Voyage::new(self.seed)
  self.screen.show(Play)
  self.fx.clear()
  self.sail(0)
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
  self.streaks.step()
  for i in 0..<self.ripples.length() {
    self.ripples[i] = (self.ripples[i] - 1).max(0)
  }
  self.notice.step()
  if self.label_ticks > 0 {
    self.label_ticks -= 1
  } else {
    self.labels = 0
  }
  let frame = self.cutscenes.step(frame)
  if self.cutscenes.is_playing() {
    return
  }
  match self.screen.current() {
    Title => if frame.click == "start" { self.restart() }
    Teach =>
      if frame.click == "ready" {
        self.screen.show(Play)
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
        News | Trade if frame.click == "depart" => {
          self.leave()
          @kit.play(Tick)
        }
        News => ()
        Trade => self.act_market(frame)
        Arrived | Sunk => self.screen.show(Over)
      }
  }
}

///|
fn ShipGame::open_chart(self : ShipGame) -> Unit {
  self.way = self.voyage.ways().get(0).unwrap_or(0)
}

///|
/// Go back to the chart from the news or the market.
fn ShipGame::leave(self : ShipGame) -> Unit {
  self.voyage.depart() |> ignore
  self.open_chart()
}

///|
/// Whether an order can be given. If not, say why.
fn ShipGame::allows(self : ShipGame, problem : String) -> Bool {
  if problem == "" {
    return true
  }
  self.notice.refuse(problem)
  false
}

///|
fn ShipGame::sail(self : ShipGame, row : Int32) -> Unit {
  if !self.voyage.sail(row) {
    return
  }
  self.notice.clear()
  if self.voyage.stage == Fight {
    self.open_battle()
    if self.voyage.place().kind is Sea(Flagship) {
      self.cutscenes.play(self.meet_flagship())
    } else if lesson(self.voyage.column) is Some(_) {
      self.screen.show(Teach)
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
  } else if @kit.spot_numbers(frame.click, "way_") is [row] &&
    ways.contains(row) {
    self.way = row
    @kit.play(Tick)
  }
}

///|
fn ShipGame::act_deals(self : ShipGame, frame : @kit.Frame) -> Unit {
  let voyage = self.voyage
  guard @kit.spot_numbers(frame.click, "deal_") is [i] &&
    voyage.page is Some(page) &&
    page.deals.get(i) is Some(deal) &&
    self.allows(voyage.deal_problem(deal)) else {
    return
  }
  voyage.choose(i) |> ignore
  // A certain result was on the button already; only luck needs a page.
  if voyage.stage == News && deal.chances.length() == 1 {
    if voyage.news.length() > 0 {
      self.notice.say(self.gains_text(voyage.news) + "。")
    }
    self.leave()
  }
  if voyage.stage == Fight {
    self.open_battle()
    @kit.play(Start)
  } else if self.bad_news() {
    self.fx.shake(8.0)
    @kit.play(Hurt)
  } else {
    @kit.play(Coin)
  }
}

///|
/// The last deal cost hull.
fn ShipGame::bad_news(self : ShipGame) -> Bool {
  self.voyage.news.iter().any(gain => gain is Hull(n) && n < 0)
}

///|
fn ShipGame::act_market(self : ShipGame, frame : @kit.Frame) -> Unit {
  let voyage = self.voyage
  if @kit.spot_numbers(frame.click, "ware_") is [i] &&
    voyage.wares.get(i) is Some(ware) &&
    self.allows(voyage.buy_problem(ware)) {
    voyage.buy(ware) |> ignore
    self.notice.say(ware_name(ware) + "。" + self.ware_effect(ware) + "。")
    @kit.play(Coin)
  }
  if @kit.spot_numbers(frame.click, "sell_") is [i] &&
    voyage.ship.guns.get(i) is Some({ kind, .. }) &&
    self.allows(voyage.sell_problem(i)) {
    voyage.sell(i) |> ignore
    self.notice.say(
      gun_name(kind) + "を金貨 \{kind.resale()} 枚で売りました。",
    )
    @kit.play(Coin)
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
  let screen = self.screen.id()
  "{\"screen\":\"\{screen}\",\"paused\":\{self.paused},\"voyage\":\{self.voyage.snapshot()}}"
}
