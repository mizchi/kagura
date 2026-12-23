///|
#derive(Eq)
priv enum Screen {
  Title
  Shop
  Fight
  /// What each tool did in the fight that just ended.
  Report
  Over
}

///|
/// The tool in hand. `grip` is the cell of the tool under the pointer.
priv struct Held {
  source : @sim.Source
  turn : Int32
  grip : Int32
}

///|
/// The pointed place, worked out once per step instead of on every draw.
priv struct Preview {
  attempt : @sim.Attempt
  outlook : @sim.Outlook
}

///|
/// A line from a tool to whoever it worked on.
priv struct Shot {
  from : (Double, Double)
  to : (Double, Double)
  color : Int32
  mut age : Int32
}

///|
priv struct PackDuel {
  mut run : @sim.Run
  mut screen : Screen
  mut held : Held?
  /// Spot a drag started on, or "" when the tool was picked up with a click.
  mut drag_from : String
  mut hover : String
  /// Where the pointer was left when the shop opened. Until it moves, it is not
  /// pointing at the card that happens to be under it.
  mut rest : (Double, Double)?
  mut preview : Preview?
  mut outlook : @sim.Outlook
  mut fast : Bool
  /// The first big attack waits for the player's first brace.
  mut lesson : Bool
  /// Big attacks stopped before the latest brace, to tell whether it came early.
  mut parried_before : Int32
  mut notice : String
  mut notice_ticks : Int32
  /// Steps since the last blow, to let it be seen.
  mut ended : Int32
  fx : @kit.Fx
  shots : Array[Shot]
}

///|
let shot_life : Int32 = 12

///|
fn PackDuel::new(seed : Int32) -> PackDuel {
  let run = @sim.Run::new(seed)
  {
    run,
    screen: Title,
    held: None,
    drag_from: "",
    hover: "",
    rest: None,
    preview: None,
    outlook: run.outlook(run.bag),
    fast: false,
    lesson: false,
    parried_before: 0,
    notice: "",
    notice_ticks: 0,
    ended: 0,
    fx: @kit.Fx::new(),
    shots: [],
  }
}

///|
fn PackDuel::restart(self : PackDuel, frame : @kit.Frame) -> Unit {
  // The desktop seed is always the same; the time of the click is not.
  self.run = @sim.Run::new(@kit.host_seed() + frame.tick)
  self.rest = Some((frame.x, frame.y))
  self.screen = Shop
  self.let_go()
  self.outlook = self.run.outlook(self.run.bag)
  self.notice_ticks = 0
  self.fx.clear()
  self.shots.clear()
  @kit.play(Start)
}

///|
/// Replace the hint for a while, for refusals and one-time news.
fn PackDuel::say(self : PackDuel, text : String) -> Unit {
  self.notice = text
  self.notice_ticks = 150
}

///|
fn PackDuel::refuse(self : PackDuel, text : String) -> Unit {
  self.say(text)
  @kit.play(Deny)
}

///|
fn PackDuel::let_go(self : PackDuel) -> Unit {
  self.held = None
  self.drag_from = ""
  self.preview = None
}

///|
impl @kit.Game for PackDuel with fn step(self, frame) {
  self.fx.step()
  for shot in self.shots {
    shot.age += 1
  }
  self.shots.retain(shot => shot.age < shot_life)
  if self.notice_ticks > 0 {
    self.notice_ticks -= 1
  }
  match self.screen {
    Title =>
      if frame.click == "start" {
        self.screen = Shop
        self.rest = Some((frame.x, frame.y))
        @kit.play(Start)
      }
    Shop => self.step_shop(frame)
    Fight => self.step_fight(frame)
    Report => if frame.click == "next" { self.leave_report(frame) }
    Over => if frame.click == "retry" { self.restart(frame) }
  }
}

///|
/// The number after `prefix` in a spot id, or None.
fn id_number(id : String, prefix : String) -> Int32? {
  guard id.has_prefix(prefix) && id.length() == prefix.length() + 1 else {
    return None
  }
  Some(id.code_unit_at(prefix.length()).to_int() - '0')
}

///|
/// Column and row of a pack cell's spot id.
fn id_cell(id : String, prefix : String) -> (Int32, Int32)? {
  guard id.has_prefix(prefix) && id.length() == prefix.length() + 3 else {
    return None
  }
  let at = prefix.length()
  Some(
    (id.code_unit_at(at).to_int() - '0', id.code_unit_at(at + 2).to_int() - '0'),
  )
}

///|
fn PackDuel::step_shop(self : PackDuel, frame : @kit.Frame) -> Unit {
  let picked = self.held is None
  if frame.cancel && self.held is Some(_) {
    self.let_go()
    @kit.play(Tick)
  }
  if frame.click != "" {
    self.drag_from = ""
    self.click_shop(frame.click)
    if picked && self.held is Some(_) && frame.pressed {
      self.drag_from = frame.click
    }
  } else if frame.drop != "" &&
    self.drag_from != "" &&
    frame.drop != self.drag_from {
    self.drag_from = ""
    self.click_shop(frame.drop)
  }
  if frame.released {
    self.drag_from = ""
  }
  if self.screen == Shop {
    if self.rest is Some(rest) && rest != (frame.x, frame.y) {
      self.rest = None
    }
    let pointing = self.rest is None || self.held is Some(_)
    self.look(if pointing { frame.hover } else { "" })
  }
}

///|
/// A press on a spot, or a drag let go over it: both mean the same.
fn PackDuel::click_shop(self : PackDuel, id : String) -> Unit {
  let run = self.run
  match id {
    "fight" => self.start_fight()
    "reroll" =>
      if run.reroll() {
        self.let_go()
        @kit.play(Tick, pitch=0.7)
      } else {
        self.refuse(run.reroll_problem())
      }
    "widen" =>
      if run.widen() {
        self.changed()
        self.say("袋が広がりました。")
        @kit.play(LevelUp)
      } else {
        self.refuse(run.widen_problem())
      }
    "turn" => self.turn_held()
    "cancel" => self.let_go()
    "sell" =>
      if self.held is Some({ source: Own(id), .. }) &&
        run.held(Own(id)) is Some(piece) {
        run.sell(id) |> ignore
        self.let_go()
        self.changed()
        self.fx.pop(610.0, 330.0, "+\{piece.refund()}", @kit.gold)
        @kit.play(Coin)
      }
    _ =>
      if id_number(id, "offer_") is Some(index) {
        self.click_offer(index)
      } else if id_number(id, "shelf_") is Some(index) {
        self.click_shelf(index)
      } else if id_cell(id, "cell_") is Some((x, y)) {
        self.click_cell(x, y)
      }
  }
}

///|
fn PackDuel::click_offer(self : PackDuel, index : Int32) -> Unit {
  if self.held is Some({ source: Card(held), .. }) && held == index {
    self.let_go()
    return
  }
  let missing = self.run.shortage(Card(index))
  if missing > 0 {
    self.refuse(
      "あと \{missing} ゴールド足りません。持っている道具を売ることもできます。",
    )
    return
  }
  self.pick_up(Card(index), 0, 0)
}

///|
fn PackDuel::pick_up(
  self : PackDuel,
  source : @sim.Source,
  turn : Int32,
  grip : Int32,
) -> Unit {
  self.held = Some({ source, turn, grip, })
  self.notice_ticks = 0
  self.preview = None
  @kit.play(Tick)
}

///|
fn PackDuel::turn_held(self : PackDuel) -> Unit {
  if self.held is Some(held) {
    self.held = Some({ ..held, turn: (held.turn + 1) % 4, })
    self.preview = None
    @kit.play(Tick, pitch=1.3)
  }
}

///|
fn PackDuel::click_shelf(self : PackDuel, index : Int32) -> Unit {
  match self.held {
    None =>
      if self.run.shelf[index] is Some(piece) {
        self.pick_up(Own(piece.id), piece.turn, 0)
      }
    Some(held) => {
      let problem = self.run.store(held.source, index)
      if problem != "" {
        self.refuse(problem)
        return
      }
      self.let_go()
      self.changed()
      @kit.play(Place)
    }
  }
}

///|
/// Top left of the held tool when its grip is over (x, y).
fn PackDuel::corner(
  self : PackDuel,
  held : Held,
  x : Int32,
  y : Int32,
) -> (Int32, Int32) {
  guard self.run.held(held.source) is Some(piece) else { return (x, y) }
  let cells = piece.kind.cells(held.turn)
  let (dx, dy) = cells[held.grip]
  (x - dx, y - dy)
}

///|
fn PackDuel::click_cell(self : PackDuel, x : Int32, y : Int32) -> Unit {
  let run = self.run
  guard self.held is Some(held) else {
    if run.bag.at(x, y) is Some(piece) {
      let grip = piece.cells().search((x, y)).unwrap_or(0)
      self.pick_up(Own(piece.id), piece.turn, grip)
    }
    return
  }
  let (left, top) = self.corner(held, x, y)
  let attempt = run.place(held.source, held.turn, left, top)
  match attempt.outcome {
    Refused(reason) => {
      self.refuse(reason)
      return
    }
    Put => self.let_go()
    Merged(level) => {
      self.let_go()
      self.say(
        "\{kind_name(run.bag.find(attempt.id).unwrap().kind)}が★\{level}になりました。",
      )
      @kit.play(LevelUp)
    }
    Swapped(moved) => {
      // The tool that made room is now in hand, waiting for its new place.
      self.let_go()
      let piece = run.held(Own(moved[0])).unwrap()
      self.held = Some({ source: Own(piece.id), turn: piece.turn, grip: 0, })
      self.say(
        "\{kind_name(piece.kind)}と入れ替えました。次に置く場所を選びます。Escで置き場に残します。",
      )
    }
  }
  @kit.play(Place)
  self.changed()
  if run.bag.find(attempt.id) is Some(piece) {
    let (cx, cy) = piece_center(piece, my_bag_x)
    self.fx.burst(cx, cy, kind_color(piece.kind))
  }
}

///|
/// The pack changed: measure it again.
fn PackDuel::changed(self : PackDuel) -> Unit {
  self.outlook = self.run.outlook(self.run.bag)
  self.preview = None
}

///|
/// Work out what a click at the pointed cell would do.
fn PackDuel::look(self : PackDuel, hover : String) -> Unit {
  if hover == self.hover && self.preview is Some(_) {
    return
  }
  self.hover = hover
  self.preview = if self.held is Some(held) &&
    id_cell(hover, "cell_") is Some((x, y)) {
    let (left, top) = self.corner(held, x, y)
    let attempt = self.run.attempt(held.source, held.turn, left, top)
    let outlook = if attempt.outcome is Refused(_) {
      self.outlook
    } else {
      self.run.outlook(attempt.bag)
    }
    Some({ attempt, outlook, })
  } else {
    None
  }
}

///|
impl @kit.Game for PackDuel with fn snapshot(self) {
  let value : Json = {
    "screen": match self.screen {
      Title => "title"
      Shop => "shop"
      Fight => "fight"
      Report => "report"
      Over => "over"
    },
    "held": match self.held {
      Some(held) =>
        match self.run.held(held.source) {
          Some(piece) => Json::string(piece.kind.id())
          None => Json::null()
        }
      None => Json::null()
    },
    "lesson": self.lesson,
    "wins_still": self.outlook.still.wins(),
    "wins_braced": self.outlook.braced.wins(),
    "run": self.run.snapshot(),
  }
  value.stringify()
}
