///|
fn Rogue::note(self : Rogue, text : String, color : Int32) -> Unit {
  self.log.push({ text, color, })
  if self.log.length() > 40 {
    self.log.remove(0) |> ignore
  }
}

///|
/// Turn what happened into words, sounds and effects.
fn Rogue::react(self : Rogue) -> Unit {
  let world = self.world
  let events = world.events.copy()
  world.events.clear()
  // Words of the last turn would cover those of this one.
  if events.length() > 0 {
    self.fx.clear()
  }
  let mut wounds = 0
  for event in events {
    self.react_to(event, wounds)
    if event is Wounded(_, _) {
      wounds += 1
    }
  }
  let floor = world.floor()
  if floor.cells[world.at] == VaultDoor && !self.opened.contains(world.depth) {
    self.opened.push(world.depth)
  }
  if world.status == Won {
    self.burst(world.at, @kit.gold, count=40, speed=4.0)
    @kit.play(Win)
  }
}

///|
/// `wounds` counts those already taken this turn.
fn Rogue::react_to(self : Rogue, event : @sim.Event, wounds : Int32) -> Unit {
  let world = self.world
  let (px, py) = self.center_of(world.at)
  match event {
    Struck(kind, at, damage, fell) => self.show_blow(kind, at, damage, fell)
    Wounded(kind, damage) => self.show_wound(kind, damage, wounds)
    Shot(at) => {
      self.burst(at, @kit.sky, count=4)
      @kit.play(Shoot)
    }
    Aimed(at) => self.warn(at, "ねらい", @kit.orange)
    Raised(_, at) => self.warn(at, "振り上げ", @kit.bad)
    Slammed(at, landed) => self.show_slam(at, landed)
    Noticed(_, at) => if world.lit[at] { self.warn(at, "!", @kit.gold) }
    Enraged(at) => {
      self.warn(at, "走り出した", @kit.bad)
      self.note(
        "番人が走り出しました。もう歩いてはよけきれません。",
        @kit.bad,
      )
    }
    Followed(kind) =>
      self.note(
        "\{monster_name(kind)}が階段をついてきました。",
        @kit.bad,
      )
    Poisoned => self.fx.pop(px, py + 6.0, "毒", 0xb8e05a)
    Found(item) => self.react_found(item)
    Armored => {
      self.fx.pop(px, py - 12.0, "守り+1", @kit.sky)
      self.note(
        "防具を身につけました。受ける傷が1ずつ減ります。",
        @kit.sky,
      )
      @kit.play(LevelUp)
    }
    Drank(effect) =>
      self.note(
        "\{item_name(world, effect)}を使いました。\{effect_text(effect)}",
        @kit.violet,
      )
    LearnedEffect(effect) => self.show_discovery(effect)
    LearnedTrait(kind) => {
      self.note(
        "手帳: \{monster_name(kind)}は\{monster_trait(kind)}",
        @kit.violet,
      )
      self.keep_notes()
    }
    Healed(amount) => {
      self.fx.pop(px, py - 12.0, "+\{amount}", @kit.good, size=1.5)
      self.fx.burst(px, py, @kit.good, count=16)
    }
    Burned(at) => self.burst(at, @kit.orange, count=16, speed=3.0)
    Jumped(_, to) => {
      self.jump_to_player()
      self.burst(to, @kit.violet, count=20)
    }
    Leveled(level) => {
      self.fx.pop(px, py - 34.0, "レベル\{level}", @kit.gold)
      @kit.play(LevelUp)
    }
    Arrived(depth, first) => self.show_arrival(depth, first)
    TorchOut => {
      self.notice.say(
        "たいまつが消えました。寒さで8ターンにHPが1減ります。急いで階段を降ります。",
      )
      self.auto = Still
      @kit.play(Hurt)
    }
    Chilled => self.fx.pop(px, py - 12.0, "寒さ -1", @kit.sky)
  }
}

///|
fn Rogue::burst(
  self : Rogue,
  at : Int32,
  color : Int32,
  count~ : Int32,
  speed? : Double,
) -> Unit {
  let (x, y) = self.center_of(at)
  self.fx.burst(x, y, color, count~, speed?)
}

///|
fn Rogue::show_blow(
  self : Rogue,
  kind : @sim.MonsterKind,
  at : Int32,
  damage : Int32,
  fell : Bool,
) -> Unit {
  let name = monster_name(kind)
  let (px, py) = self.center_of(self.world.at)
  let (x, y) = self.center_of(at)
  self.marks.add({ kind, at, fell, })
  self.fx.pop(x, y - 12.0, "\{damage}", @kit.ink)
  self.lunge = (
    (x - px).max(-1.0).min(1.0) * 9.0,
    (y - py).max(-1.0).min(1.0) * 9.0,
  )
  if fell {
    self.kills += 1
    self.fx.burst(x, y, monster_color(kind), count=14)
    self.note("\{name}を倒しました。", @kit.good)
    @kit.play(Coin)
  } else {
    self.note("\{name}に\{damage}の傷を与えました。", @kit.ink)
    @kit.play(Hit)
  }
}

///|
/// The numbers of wounds taken in one turn stand side by side.
fn Rogue::show_wound(
  self : Rogue,
  kind : @sim.MonsterKind,
  damage : Int32,
  before : Int32,
) -> Unit {
  let (x, y) = self.center_of(self.world.at)
  let left = x + before.to_double() * 30.0
  self.fx.pop(left, y - 12.0, "-\{damage}", @kit.bad, size=1.5)
  self.fx.shake((damage.to_double() * 0.6).min(8.0))
  self.hurt_ticks = 16
  self.note(
    "\{monster_name(kind)}から\{damage}の傷を受けました。",
    @kit.bad,
  )
  @kit.play(if self.world.status == Lost { Lose } else { Hurt })
}

///|
fn Rogue::show_slam(self : Rogue, at : Int32, landed : Bool) -> Unit {
  let (x, y) = self.center_of(at)
  self.fx.burst(x, y, @kit.orange, count=10)
  if !landed {
    self.fx.pop(x, y - 12.0, "はずれ", @kit.good)
    self.note("振り下ろしは当たりませんでした。", @kit.good)
    @kit.play(Place)
  }
}

///|
/// What an unknown item turned out to be.
fn Rogue::show_discovery(self : Rogue, effect : @sim.Effect) -> Unit {
  let (x, y) = self.center_of(self.world.at)
  self.notice.say(
    "\{look_name(self.world, effect)}は\{effect_name(effect)}の\{item_noun(effect)}でした。\{effect_text(effect)}",
  )
  self.fx.pop(x, y - 34.0, "分かった", @kit.violet)
  self.keep_notes()
  @kit.play(LevelUp)
}

///|
fn Rogue::show_arrival(self : Rogue, depth : Int32, first : Bool) -> Unit {
  self.places.clear()
  self.marks.clear()
  self.jump_to_player()
  self.note(
    if first {
      "\{floor_name(depth)}に着きました。油が\{@sim.stair_oil}増えました。"
    } else {
      "\{floor_name(depth)}にもどりました。"
    },
    @kit.sky,
  )
  @kit.play(Start)
}

///|
/// A word above an enemy about to do something.
fn Rogue::warn(self : Rogue, at : Int32, text : String, color : Int32) -> Unit {
  let (x, y) = self.center_of(at)
  self.fx.pop(x, y - 16.0, text, color)
  @kit.play(Tick)
}

///|
fn Rogue::react_found(self : Rogue, item : @sim.Item) -> Unit {
  let world = self.world
  match item {
    Dose(effect) => {
      self.note("\{item_name(world, effect)}を拾いました。", @kit.gold)
      @kit.play(Coin)
    }
    Arm(_) => @kit.play(Place)
    Plate => ()
  }
}
