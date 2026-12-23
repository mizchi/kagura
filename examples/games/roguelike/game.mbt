///|
#derive(Eq)
priv enum Screen {
  Title
  Play
  Over
}

///|
/// What goes on by itself until something happens or the player interrupts.
#derive(Eq)
priv enum Auto {
  Still
  Exploring
  Resting
  Walking(Int32)
}

///|
priv struct Entry {
  text : String
  color : Int32
}

///|
/// A hit or a fall, shown for a moment after the rules have moved on.
priv struct Mark {
  kind : @sim.MonsterKind
  at : Int32
  fell : Bool
  mut age : Int32
}

///|
priv struct Rogue {
  /// The first attempt's; every retry derives its own.
  seed : Int32
  mut world : @sim.World
  mut screen : Screen
  mut auto : Auto
  /// Steps until the next automatic turn.
  mut beat : Int32
  /// The notes are open over whatever is behind them.
  mut reading : Bool
  /// Item slot whose card is open, or -1.
  mut picked : Int32
  /// Enemy the player clicked, whose details stay open.
  mut watched : Int32
  mut notice : String
  mut notice_ticks : Int32
  /// The notice answers a command, so it goes before any warning.
  mut refused : Bool
  mut lesson : String
  taught : Array[Lesson]
  /// Why the last exploring stopped, if nothing has happened since.
  mut blocked : @sim.Pause?
  mut advice : @sim.Advice
  log : Array[Entry]
  mut kills : Int32
  mut facts_before : Int32
  /// Floors whose closed room was entered.
  opened : Array[Int32]
  /// Steps since the game ended, to let the last moment be seen.
  mut ended : Int32
  /// A held key must be let go after an enemy came into view.
  mut startled : Bool
  fx : @kit.Fx
  marks : Array[Mark]
  /// Where enemies are drawn, gliding toward where they are.
  places : Map[Int32, (Double, Double)]
  mut place : (Double, Double)
  mut camera : (Double, Double)
  mut lunge : (Double, Double)
  mut hurt_ticks : Int32
}

///|
let save_key : String = "roguelike.notes"

///|
fn Rogue::new(seed~ : Int32 = @kit.host_seed()) -> Rogue {
  let knowledge = @sim.Knowledge::from_text(@kit.load(save_key))
  let world = @sim.World::new(seed, knowledge~)
  let game = {
    seed,
    world,
    screen: Title,
    auto: Still,
    beat: 0,
    reading: false,
    picked: -1,
    watched: -1,
    notice: "",
    notice_ticks: 0,
    refused: false,
    lesson: "",
    taught: [],
    blocked: None,
    advice: Explore,
    log: [],
    kills: 0,
    facts_before: 0,
    opened: [],
    ended: 0,
    startled: false,
    fx: @kit.Fx::new(),
    marks: [],
    places: Map([]),
    place: cell_place(world.at),
    camera: (0.0, 0.0),
    lunge: (0.0, 0.0),
    hurt_ticks: 0,
  }
  game.begin(world)
  game
}

///|
/// Take over a fresh world. What was taught stays taught.
fn Rogue::begin(self : Rogue, world : @sim.World) -> Unit {
  self.world = world
  self.auto = Still
  self.picked = -1
  self.watched = -1
  self.notice = ""
  self.lesson = ""
  self.blocked = None
  self.advice = world.advice()
  self.log.clear()
  self.kills = 0
  self.facts_before = world.knowledge.facts()
  self.opened.clear()
  self.ended = 0
  self.fx.clear()
  self.marks.clear()
  self.places.clear()
  self.place = cell_place(world.at)
  self.camera = self.camera_target()
}

///|
fn Rogue::restart(self : Rogue) -> Unit {
  let seed = self.seed + self.world.knowledge.attempts * 7919
  self.begin(@sim.World::new(seed, knowledge=self.world.knowledge))
  self.screen = Play
  @kit.play(Start)
}

///|
/// Replace the hint for two seconds, for refusals and one-time news.
fn Rogue::say(self : Rogue, text : String) -> Unit {
  self.notice = text
  self.notice_ticks = 150
  self.refused = false
}

///|
fn Rogue::refuse(self : Rogue, text : String) -> Unit {
  self.say(text)
  self.refused = true
  @kit.play(Deny)
}

///|
/// Explain something the first time it matters. It stays until the next turn.
fn Rogue::teach(self : Rogue, lesson : Lesson) -> Unit {
  if !self.taught.contains(lesson) {
    self.taught.push(lesson)
    self.lesson = lesson_text(lesson, self.world)
  }
}

///|
impl @kit.Game for Rogue with fn step(self, frame) {
  self.fx.step()
  self.glide()
  if self.notice_ticks > 0 {
    self.notice_ticks -= 1
    if self.notice_ticks == 0 {
      self.notice = ""
    }
  }
  if self.reading {
    if frame.click == "close" || frame.cancel || frame.key(Char('K')) {
      self.reading = false
      @kit.play(Tick)
    }
    return
  }
  if frame.click == "notes" {
    self.reading = true
    self.auto = Still
    @kit.play(Tick)
    return
  }
  match self.screen {
    Title =>
      if frame.click == "start" {
        self.screen = Play
        @kit.play(Start)
      }
    Over => if frame.click == "retry" { self.restart() }
    Play =>
      if self.world.status == Playing {
        self.act(frame)
      } else {
        self.ended += 1
        if self.ended > 50 {
          self.screen = Over
        }
      }
  }
}

///|
fn Rogue::start(self : Rogue, auto : Auto) -> Unit {
  self.auto = auto
  self.beat = 0
  self.picked = -1
  let acts = self.world.acts
  self.carry_on()
  // The first beat explains why nothing can start.
  if self.auto == Still && self.world.acts == acts && self.notice == "" {
    if self.blocked is Some(pause) {
      let why = refusal(pause)
      if why != "" {
        self.refuse(why)
      }
    }
  }
}

///|
let walk_beat : Int32 = 4

///|
let rest_beat : Int32 = 2

///|
/// One turn of whatever is going on, and the reasons to stop.
fn Rogue::carry_on(self : Rogue) -> Unit {
  let world = self.world
  let bold = self.blocked is Some(Sleeper)
  let mut pause : @sim.Pause? = None
  let taught = self.taught.length()
  self.turn(() => {
    let before = world.acts
    pause = match self.auto {
      Exploring => world.explore(bold~)
      Resting => world.rest()
      Walking(to) => world.travel(to)
      Still => None
    }
    world.acts > before || world.status != Playing
  })
  self.beat = if self.auto == Resting { rest_beat } else { walk_beat }
  if self.taught.length() > taught {
    // Something new was explained; let it be read.
    self.auto = Still
  }
  if pause is Some(why) {
    self.auto = Still
    self.blocked = pause
    let text = pause_text(world, why)
    if text != "" {
      self.note(text, @kit.sky)
    }
  } else if bold && self.auto == Exploring {
    self.blocked = Some(Sleeper)
  }
}

///|
/// Do something that takes a turn, then show what came of it.
fn Rogue::turn(self : Rogue, act : () -> Bool) -> Unit {
  self.notice = ""
  self.blocked = None
  let lesson = self.lesson
  if !act() {
    return
  }
  if self.lesson == lesson {
    self.lesson = ""
  }
  self.react()
  self.watch_for_lessons()
  self.advice = self.world.advice()
  if self.world.status != Playing {
    self.auto = Still
    self.picked = -1
    self.keep_notes()
  }
}

///|
fn Rogue::keep_notes(self : Rogue) -> Unit {
  @kit.save(save_key, self.world.knowledge.to_text())
}

///|
/// Introduce things one at a time, in the order they start to matter.
fn Rogue::watch_for_lessons(self : Rogue) -> Unit {
  let world = self.world
  let floor = world.floor()
  let count = self.taught.length()
  // At most one per turn: the first that fits.
  fn once(when_ : Bool, lesson : Lesson) {
    if when_ && self.taught.length() == count {
      self.teach(lesson)
    }
  }

  for monster in world.visible() {
    once(true, Meet(monster.kind))
  }
  once(world.foes().length() > 2, Pack)
  if world.foes().length() == 0 {
    for stack in world.pack {
      if !world.knows(stack.effect) {
        once(true, if stack.effect.is_potion() { Potion } else { Scroll })
      }
    }
    once(world.hp * 10 < world.max_hp * 6, Wounds)
    once(floor.down >= 0 && world.lit[floor.down], Stairs)
    once(
      world.depth < @sim.depth_count &&
      world.vault_door() is Some(door) &&
      world.lit[door],
      Closed,
    )
    once(world.torch * 2 < @sim.start_torch, Oil)
  }
}

///|
impl @kit.Game for Rogue with fn snapshot(self) {
  let state = self.world.state()
  let screen : Map[String, Json] = {
    "screen": match self.screen {
      Title => "title"
      Play => "play"
      Over => "over"
    },
    "reading": self.reading,
    "auto": self.auto != Still,
    "picked": self.picked,
    "kills": self.kills,
    "facts": self.world.knowledge.facts(),
    "hint": self.hint().0,
  }
  for name, value in screen {
    state[name] = value
  }
  Json::object(state).stringify()
}
