///|
#derive(Eq)
priv enum Screen {
  Title
  Embark
  Map
  Prepare
  Fight
  Spoils
  Camp
  Event
  Merchant
  Over
}

///|
/// Its name in `flow/definition.mbt`.
fn Screen::id(self : Screen) -> String {
  match self {
    Title => "title"
    Embark => "embark"
    Map => "map"
    Prepare => "prepare"
    Fight => "fight"
    Spoils => "spoils"
    Camp => "camp"
    Event => "event"
    Merchant => "merchant"
    Over => "over"
  }
}

///|
/// What the player has picked up.
#derive(Eq)
priv enum Held {
  Nothing
  /// A hero, by id.
  Hero(Int32)
  /// Something in the bag, by index.
  Loot(Int32)
}

///|
/// Whom the panel on the right describes.
#derive(Eq)
priv enum Pin {
  Nobody
  Hero(Int32)
  /// A foe before the battle, by index of its post.
  Foe(Int32)
  /// Someone in the battle, by id.
  Fighter(Int32)
}

///|
/// What is kept between runs.
#derive(ToJson, FromJson)
priv struct Record {
  version : Int32
  /// Highest difficulty that can be chosen.
  mut open : Int32
  /// Furthest step reached at each difficulty, and wins there.
  best : Array[Int32]
  cleared : Array[Int32]
}

///|
/// How a run ended.
priv struct Ending {
  level : Int32
  steps : Int32
  won : Bool
}

///|
/// Something drawn over the board for a moment.
priv enum Streak {
  /// A blow from one point to another.
  Slash(Double, Double, Bool, @sim.School)
  Ray(Double, Double, Double, Double, @sim.School)
  Ring(Double, Double, Double, @sim.School)
}

///|
/// One entry of the battle's log.
priv struct Line {
  text : String
  detail : String
  color : Int32
  /// The number on the die, or 0 when none was thrown.
  die : Int32
}

///|
priv struct Twentyfold {
  mut run : @sim.Run?
  mut battle : @sim.Battle?
  screen : @scene_flow.SceneState[Screen]
  mut record : Record
  /// Results that the storage has not taken yet.
  endings : Array[Ending]
  /// Text of the run as this window last stored or found it.
  mut kept : String
  mut difficulty : Int32
  mut held : Held
  mut pin : Pin
  /// The spot the pointer went down on, while it is down.
  mut grab : String
  /// Whether this very press picked something up.
  mut fresh : Bool
  mut grab_x : Double
  mut grab_y : Double
  mut dragging : Bool
  mut hover : String
  /// Battle steps per frame.
  mut speed : Int32
  mut frame : Int32
  /// Runs started, so a retry is another labyrinth.
  mut runs : Int32
  notice : @kit.Notice
  fx : @kit.Fx
  streaks : @kit.Trails[Streak]
  log : Array[Line]
  /// Frames since the present screen appeared, or since the die was thrown.
  mut since : Int32
  /// Frames since the battle ended.
  mut ended : Int32
  /// Whether the next check of a story uses inspiration.
  mut inspired : Bool
  /// Page of the bag on show.
  mut bag_shown : Int32
  /// Whether giving up the run has to be confirmed.
  mut leaving : Bool
  mut quiet : Int32
  /// Which side of a fighter the last number went to.
  mut pop_right : Bool
}

///|
let run_key : String = "kagura.twentyfold.run"

///|
let record_key : String = "kagura.twentyfold.record"

///|
fn blank_record() -> Record {
  { version: 1, open: 1, best: [0, 0, 0, 0, 0], cleared: [0, 0, 0, 0, 0], }
}

///|
fn read_record(text : String) -> Record {
  let record : Record = try @json.from_json(@json.parse(text)) catch {
    _ => blank_record()
  } noraise {
    record => record
  }
  let levels = @sim.difficulty_names.length()
  if record.best.length() == levels &&
    record.cleared.length() == levels &&
    record.open >= 0 &&
    record.open < levels {
    record
  } else {
    blank_record()
  }
}

///|
fn Record::add(self : Record, ending : Ending) -> Unit {
  let level = ending.level
  self.best[level] = self.best[level].max(ending.steps)
  if ending.won {
    self.cleared[level] += 1
    self.open = self.open.max(level + 1).min(@sim.difficulty_names.length() - 1)
  }
}

///|
fn Twentyfold::new() -> Twentyfold {
  let record = read_record(@kit.load(record_key))
  let kept = @kit.load(run_key)
  {
    run: @sim.Run::restore(kept),
    kept,
    battle: None,
    screen: @scene_flow.SceneState::new(@flow.definition(), Title, Screen::id),
    record,
    endings: [],
    difficulty: record.open.min(1),
    held: Nothing,
    pin: Nobody,
    grab: "",
    fresh: false,
    grab_x: 0.0,
    grab_y: 0.0,
    dragging: false,
    hover: "",
    speed: 1,
    frame: 0,
    runs: 0,
    notice: @kit.Notice::new(ticks=200),
    fx: @kit.Fx::new(),
    streaks: @kit.Trails::new(20),
    log: [],
    since: 0,
    ended: 0,
    inspired: false,
    bag_shown: 0,
    leaving: false,
    quiet: 0,
    pop_right: false,
  }
}

///|
/// Pictures still on their way. The first screen waits for them.
fn loading() -> Bool {
  !sheets.iter().all(sheet => sheet.settled())
}

///|
/// The screen a run is at when no battle is being watched.
fn stage_screen(run : @sim.Run) -> Screen {
  match run.stage {
    Embark(_) => Embark
    Road => Map
    Prepare(_) => Prepare
    Spoils(_) => Spoils
    Camp => Camp
    Happen(_) | Told(_) => Event
    Trade(_) => Merchant
    Ended(_) => Over
  }
}

///|
/// Show the screen the run has moved to, and save it.
fn Twentyfold::follow(self : Twentyfold) -> Unit {
  guard self.run is Some(run) else { return }
  let next = stage_screen(run)
  if self.screen.current() != next {
    self.screen.show(next)
    self.since = 0
    self.inspired = false
    self.put_down()
    self.pin = Nobody
    self.fx.clear()
    self.streaks.clear()
  }
  self.keep(run)
}

///|
/// Save the run. One that has ended is given up, but only once its result is
/// stored: until then it can be taken up again before its last battle.
fn Twentyfold::keep(self : Twentyfold, run : @sim.Run) -> Unit {
  if !(run.stage is Ended(_)) {
    let text = run.save()
    if @kit.update(run_key, _ => text) {
      self.kept = text
    }
  } else if self.store_endings() {
    // By now the storage may hold the run of another window.
    let kept = self.kept
    if @kit.update(run_key, text => if text == kept { "" } else { text }) {
      self.kept = ""
    }
  }
}

///|
/// Add the results that are not stored yet to the record, which other windows
/// add to as well.
fn Twentyfold::store_endings(self : Twentyfold) -> Bool {
  if self.endings.is_empty() {
    return true
  }
  let stored = @kit.update(record_key, text => {
    let record = read_record(text)
    for ending in self.endings {
      record.add(ending)
    }
    self.record = record
    ToJson::to_json(record).stringify()
  })
  if stored {
    self.endings.clear()
  }
  stored
}

///|
/// Add the result of a run to the record. `keep` stores it.
fn Twentyfold::remember(self : Twentyfold, run : @sim.Run, won : Bool) -> Unit {
  let ending = { level: run.difficulty, steps: run.progress(), won, }
  self.record.add(ending)
  self.endings.push(ending)
}

///|
fn Twentyfold::embark(self : Twentyfold) -> Unit {
  self.run = Some(
    @sim.Run::new(
      @kit.host_seed() + self.runs * 7717,
      difficulty=self.difficulty,
    ),
  )
  self.runs += 1
  self.battle = None
  self.notice.clear()
  self.follow()
  @kit.play(Start)
}

///|
fn Twentyfold::put_down(self : Twentyfold) -> Unit {
  self.held = Nothing
  self.grab = ""
  self.dragging = false
}

///|
impl @kit.Game for Twentyfold with fn step(self, frame) {
  let at = (id : String) => pointed_cell(id, frame.x, frame.y)
  let frame = {
    ..frame,
    hover: at(frame.hover),
    click: at(frame.click),
    drop: at(frame.drop),
  }
  self.frame += 1
  self.since += 1
  self.hover = frame.hover
  self.fx.step()
  self.streaks.step()
  self.notice.step()
  if self.quiet > 0 {
    self.quiet -= 1
  }
  if self.leaving {
    match frame.click {
      "stay" => self.leaving = false
      "to_title" => {
        self.leaving = false
        self.battle = None
        self.screen.show(Title)
        self.since = 0
        @kit.play(Tick)
      }
      _ => if frame.cancel { self.leaving = false }
    }
    return
  }
  if frame.click == "leave_run" {
    self.leaving = true
    self.put_down()
    @kit.play(Tick)
    return
  }
  match self.screen.current() {
    Title => self.step_title(frame)
    Fight => self.step_fight(frame)
    Over =>
      match frame.click {
        "retry" => self.embark()
        "title" => {
          self.run = None
          self.screen.show(Title)
          self.since = 0
          @kit.play(Tick)
        }
        _ => ()
      }
    Prepare => self.step_prepare(frame)
    Embark | Map | Spoils | Camp | Event | Merchant =>
      if self.run is Some(run) {
        self.step_stop(run, frame)
      }
  }
}

///|
fn Twentyfold::step_title(self : Twentyfold, frame : @kit.Frame) -> Unit {
  match frame.click {
    "start" => if !loading() { self.embark() }
    "resume" =>
      if !loading() && self.run is Some(run) {
        self.screen.show(stage_screen(run))
        self.difficulty = run.difficulty
        self.since = 0
        @kit.play(Start)
      }
    id =>
      if @kit.spot_numbers(id, "level_") is [level] && level <= self.record.open {
        self.difficulty = level
        @kit.play(Tick)
      }
  }
}

///|
/// The stops of a run where nothing moves: pick one of a few things.
fn Twentyfold::step_stop(
  self : Twentyfold,
  run : @sim.Run,
  frame : @kit.Frame,
) -> Unit {
  let id = frame.click
  if id == "" {
    return
  }
  let before = (run.gold, run.fate)
  let done = match run.stage {
    Embark(_) =>
      if @kit.spot_numbers(id, "patron_") is [index] {
        run.embark(index)
        true
      } else {
        false
      }
    Road => @kit.spot_numbers(id, "node_") is [index] && run.visit(index)
    Spoils(_) =>
      if id == "skip" {
        run.skip()
        true
      } else {
        @kit.spot_numbers(id, "offer_") is [index] && run.take(index)
      }
    Camp =>
      @kit.spot_numbers(id, "evening_") is [index] && run.spend_evening(index)
    Happen(_) =>
      if id == "inspired" {
        self.inspired = !self.inspired && run.inspiration > 0
        @kit.play(Tick)
        false
      } else if @kit.spot_numbers(id, "choice_") is [index] &&
        run.choose(index, inspired=self.inspired) {
        self.since = 0
        true
      } else {
        false
      }
    Told(tale) =>
      if id == "next" && self.since >= throw_ticks(tale) {
        run.leave()
        true
      } else {
        self.since = self.since.max(throw_ticks(tale))
        false
      }
    Trade(_) =>
      if id == "next" {
        run.leave()
        true
      } else {
        @kit.spot_numbers(id, "ware_") is [index] && run.trade(index)
      }
    _ => false
  }
  if done {
    let rich = run.gold > before.0 || run.fate > before.1
    @kit.play(if rich { Coin } else { Place })
    self.follow()
    self.celebrate(run)
  }
}

///|
/// Frames a check takes until its result is known.
fn throw_ticks(tale : @sim.Tale) -> Int32 {
  if tale.roll is Some(_) {
    70
  } else {
    0
  }
}

///|
/// Tell what the rules noticed: heroes raised, ranks gained, items made.
fn Twentyfold::celebrate(self : Twentyfold, run : @sim.Run) -> Unit {
  for news in run.news {
    match news {
      Raised(id) =>
        if run.hero(id) is Some(hero) {
          let name = @sim.roster[hero.kind].name
          self.notice.say(
            "\{name}が3人そろい、★\{hero.stars}になりました。",
          )
          let (x, y) = hero_point(hero)
          if self.screen.current() == Prepare {
            self.fx.burst(x, y - 40.0, honey, count=34, speed=5.0)
            self.fx.pop(
              x,
              y - 70.0,
              "★\{hero.stars}",
              honey,
              size=2.0,
              outline=true,
            )
          }
          @kit.play(LevelUp)
        }
      RankedUp(rank) => {
        self.notice.say(
          "隊の格が\{rank}になりました。盤に\{run.limit()}人まで並べられます。",
        )
        @kit.play(LevelUp, pitch=1.2)
      }
      Forged(item) => {
        self.notice.say(
          "ルーンが合わさり、「\{@sim.items[item].name}」になりました。",
        )
        @kit.play(LevelUp, pitch=1.4)
      }
    }
  }
  run.news.clear()
}

///|
impl @kit.Game for Twentyfold with fn draw(self, canvas) {
  match self.screen.current() {
    Title => self.draw_title(canvas)
    Embark => self.draw_embark(canvas)
    Map => self.draw_map(canvas)
    Prepare => self.draw_prepare(canvas)
    Fight => self.draw_fight(canvas)
    Spoils => self.draw_spoils(canvas)
    Camp => self.draw_camp(canvas)
    Event => self.draw_event(canvas)
    Merchant => self.draw_merchant(canvas)
    Over => self.draw_over(canvas)
  }
  if self.leaving {
    draw_leaving(canvas)
  }
}

///|
fn draw_leaving(canvas : @kit.Canvas) -> Unit {
  canvas.modal(alpha=0.5)
  let (x, y) = (400.0, 270.0)
  page(canvas, x, y, 480.0, 170.0)
  canvas.text(
    screen_w / 2.0,
    y + 24.0,
    "表紙に戻りますか",
    align=Center,
    color=berry,
  )
  canvas.paragraph(
    x + 40.0,
    y + 54.0,
    400.0,
    "ここまでの旅は保存されています。表紙の「続きから」で再開できます。戦いの途中なら、その戦いの準備からになります。",
    color=bark,
  )
  |> ignore
  knob(canvas, "stay", x + 40.0, y + 118.0, 190.0, 38.0, "旅を続ける")
  knob(
    canvas,
    "to_title",
    x + 250.0,
    y + 118.0,
    190.0,
    38.0,
    "表紙に戻る",
    color=berry,
  )
}

///|
fn names(list : Array[String]) -> Json {
  Json::array(list.map(name => Json::string(name)))
}

///|
impl @kit.Game for Twentyfold with fn snapshot(self) {
  let run : Json = match self.run {
    Some(run) =>
      {
        "difficulty": run.difficulty,
        "floor": run.floor,
        "at": run.at,
        "progress": run.progress(),
        "fate": run.fate,
        "gold": run.gold,
        "rank": run.rank,
        "inspiration": run.inspiration,
        "party": Json::array(
          run.party.map(hero => {
            let one : Json = {
              "id": hero.id,
              "name": @sim.roster[hero.kind].name,
              "stars": hero.stars,
              "cell": hero.cell,
              "seat": hero.seat,
              "items": names(hero.items.map(item => @sim.items[item].name)),
            }
            one
          }),
        ),
        "shop": names(
          run.shop.map(kind => {
            if kind < 0 {
              ""
            } else {
              @sim.roster[kind].name
            }
          }),
        ),
        "bag": names(run.bag.map(item => @sim.items[item].name)),
        "relics": names(run.relics.map(relic => @sim.relics[relic].name)),
        "wins": run.wins,
        "losses": run.losses,
      }
    None => Json::null()
  }
  let battle : Json = match self.battle {
    Some(battle) =>
      {
        "tick": battle.tick,
        "ours": battle.strength(Ours),
        "theirs": battle.strength(Theirs),
        "over": battle.outcome is Some(_),
      }
    None => Json::null()
  }
  let state : Json = {
    "screen": self.screen.id(),
    "loading": loading(),
    "run": run,
    "battle": battle,
  }
  state.stringify()
}
