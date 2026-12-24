///|
/// A unit as drawn. The rules resolve an order at once; these catch up with
/// them one event at a time, so the player sees every step in order.
priv struct Actor {
  id : Int32
  side : @sim.Side
  kind : @sim.UnitKind
  /// Its middle, in cells.
  mut x : Double
  mut y : Double
  mut hp : Int32
  /// Steps left of the flash after a hit.
  mut hurt : Int32
}

///|
/// The battle as drawn.
priv struct Reel {
  world : @sim.World
  actors : Array[Actor]
  owners : Array[@sim.Side?]
  claims : Array[Int32]
  queue : Array[@sim.Event]
  /// Steps into the first event of `queue`.
  mut age : Int32
}

///|
/// Show the world as it is, except for what its events have yet to show.
fn Reel::new(world : @sim.World) -> Reel {
  let reel = {
    world,
    actors: [],
    owners: world.owners.copy(),
    claims: world.claims.copy(),
    queue: [],
    age: 0,
  }
  for unit in world.units {
    reel.enter(unit.id, unit.side, unit.kind, unit.cell, unit.hp)
  }
  reel.load()
  reel
}

///|
fn Reel::enter(
  self : Reel,
  id : Int32,
  side : @sim.Side,
  kind : @sim.UnitKind,
  cell : Int32,
  hp : Int32,
) -> Unit {
  let (x, y) = self.middle(cell)
  self.actors.push({ id, side, kind, x, y, hp, hurt: 0, })
}

///|
/// Middle of a cell, in cells.
fn Reel::middle(self : Reel, cell : Int32) -> (Double, Double) {
  let (column, row) = self.world.grid.place(cell)
  (column.to_double() + 0.5, row.to_double() + 0.5)
}

///|
/// The cell a unit is drawn on, the nearest one while it walks.
fn Reel::cell(self : Reel, actor : Actor) -> Int32 {
  self.world.grid.cell(actor.x.to_int(), actor.y.to_int())
}

///|
/// Take over what happened in the rules.
fn Reel::load(self : Reel) -> Unit {
  self.queue.append(self.world.events)
  self.world.events.clear()
}

///|
fn Reel::busy(self : Reel) -> Bool {
  self.queue.length() > 0
}

///|
fn Reel::find(self : Reel, id : Int32) -> Actor? {
  self.actors.iter().find_first(actor => actor.id == id)
}

///|
/// Walk a unit on screen before the order is given.
fn Reel::try_walk(self : Reel, unit : @sim.Troop, path : Array[Int32]) -> Unit {
  self.queue.push(Moved(unit.id, path))
}

///|
fn Reel::put_back(self : Reel, unit : @sim.Troop) -> Unit {
  if self.find(unit.id) is Some(actor) {
    let (x, y) = self.middle(unit.cell)
    actor.x = x
    actor.y = y
  }
}

///|
/// Steps per cell walked. The enemy walks slower: its moves are news.
fn pace(side : @sim.Side) -> Int32 {
  match side {
    Blue => 4
    Red => 6
  }
}

///|
/// Steps a unit is pointed out before it starts to walk.
fn lead_in(side : @sim.Side) -> Int32 {
  match side {
    Blue => 0
    Red => 10
  }
}

///|
/// Steps an event is shown for.
fn Reel::length(self : Reel, event : @sim.Event) -> Int32 {
  match event {
    Moved(id, path) => {
      guard self.find(id) is Some(actor) else { return 0 }
      if self.age == 0 &&
        (actor.x, actor.y) == self.middle(path[path.length() - 1]) {
        // The player already watched this walk while choosing.
        return 0
      }
      lead_in(actor.side) + (path.length() - 1) * pace(actor.side)
    }
    Struck(_, _, _, _) => 30
    Fell(_) => 12
    Claimed(_, _, _) => 30
    Taken(_, _, _) => 34
    Built(_, _, _, _) => 26
    Began(_, _) => 44
    Repaired(_, _) => 1
  }
}

///|
/// Move a walking unit to where it is at this step.
fn Reel::walk(self : Reel, actor : Actor, path : Array[Int32]) -> Unit {
  let pace = pace(actor.side)
  let last = path.length() - 1
  let walked = (self.age + 1 - lead_in(actor.side)).max(0)
  let leg = (walked / pace).min(last)
  let (ax, ay) = self.middle(path[leg])
  let (bx, by) = self.middle(path[(leg + 1).min(last)])
  let part = (walked % pace).to_double() / pace.to_double()
  actor.x = ax + (bx - ax) * part
  actor.y = ay + (by - ay) * part
}

///|
/// Play one step of the first queued event.
fn Tactics::advance_reel(self : Tactics) -> Unit {
  let reel = self.reel
  guard reel.queue.get(0) is Some(event) else { return }
  let length = reel.length(event)
  if reel.age == 0 {
    self.open(event)
  }
  match event {
    Moved(id, path) if length > 0 && reel.find(id) is Some(actor) =>
      reel.walk(actor, path)
    Struck(_, target, damage, _) if reel.age == blow =>
      self.land(target, damage)
    _ => ()
  }
  for actor in reel.actors {
    if actor.hurt > 0 {
      actor.hurt -= 1
    }
  }
  reel.age += 1
  if reel.age >= length {
    reel.queue.remove(0) |> ignore
    reel.age = 0
  }
}

///|
/// Step of a strike on which it lands.
let blow : Int32 = 10

///|
fn Tactics::land(self : Tactics, target : Int32, damage : Int32) -> Unit {
  guard self.reel.find(target) is Some(actor) else { return }
  actor.hp -= damage
  actor.hurt = 12
  let (x, y) = self.board().point((actor.x, actor.y))
  self.fx.pop(x, y - 26.0, "-\{damage}", @kit.ink, size=2.0)
  if damage > 0 {
    self.fx.burst(x, y, @kit.orange, count=damage + 3)
    self.fx.shake(damage.to_double())
  }
  @kit.play(if damage == 0 { Deny } else { Hit })
}

///|
/// Sound, words and effects at the start of an event.
fn Tactics::open(self : Tactics, event : @sim.Event) -> Unit {
  match event {
    Moved(id, path) => self.show_departure(id, path[0])
    Struck(from, to, damage, answer) =>
      self.show_strike(from, to, damage, answer)
    Fell(id) => self.show_fall(id)
    Claimed(id, cell, left) => self.show_claim(id, cell, left)
    Taken(_, cell, side) => self.show_taking(cell, side)
    Built(id, kind, cell, side) => self.show_building(id, kind, cell, side)
    Began(side, gain) => self.show_turn(side, gain)
    Repaired(id, hp) => self.show_repair(id, hp)
  }
}

///|
fn Tactics::show_departure(self : Tactics, id : Int32, from : Int32) -> Unit {
  guard self.reel.find(id) is Some(actor) else { return }
  self.reel.claims[from] = self.world.claims[from]
  if actor.side == Red {
    @kit.play(Tick, pitch=0.7)
  }
}

///|
fn Tactics::show_strike(
  self : Tactics,
  from : Int32,
  to : Int32,
  damage : Int32,
  answer : Bool,
) -> Unit {
  guard self.reel.find(from) is Some(attacker) &&
    self.reel.find(to) is Some(target) else {
    return
  }
  @kit.play(Shoot, pitch=if attacker.kind == Infantry { 1.4 } else { 0.6 })
  if !answer && attacker.side == Red {
    self.log.push(
      "\{unit_name(attacker.kind)}→\{unit_name(target.kind)} -\{damage}",
    )
  }
}

///|
fn Tactics::show_fall(self : Tactics, id : Int32) -> Unit {
  let reel = self.reel
  guard reel.find(id) is Some(actor) else { return }
  let (x, y) = self.board().point((actor.x, actor.y))
  self.fx.burst(x, y, team_color(actor.side), count=22, speed=3.6)
  let cell = reel.cell(actor)
  reel.claims[cell] = self.world.claims[cell]
  reel.actors.retain(other => other.id != id)
  @kit.play(Hurt)
}

///|
fn Tactics::show_claim(
  self : Tactics,
  id : Int32,
  cell : Int32,
  left : Int32,
) -> Unit {
  let (x, y) = self.board().point(self.reel.middle(cell))
  self.reel.claims[cell] = left
  self.fx.pop(x, y - 28.0, "占領 残り\{left}", @kit.gold)
  if left > 0 && self.reel.find(id) is Some(actor) && actor.side == Red {
    self.log.push("\{terrain_name(self.world.terrain[cell])}を占領中")
  }
  @kit.play(Place)
}

///|
fn Tactics::show_taking(self : Tactics, cell : Int32, side : @sim.Side) -> Unit {
  let (x, y) = self.board().point(self.reel.middle(cell))
  self.reel.owners[cell] = Some(side)
  self.reel.claims[cell] = self.world.claims[cell]
  let terrain = self.world.terrain[cell]
  let place = terrain_name(terrain)
  self.fx.burst(x, y, team_color(side), count=20)
  self.fx.pop(
    x,
    y - 28.0,
    "\{place}を占領",
    team_color(side),
    size=if terrain == Base { 2.0 } else { 1.0 },
  )
  if side == Red {
    self.log.push("\{place}を占領した")
  }
  @kit.play(if side == Blue { LevelUp } else { Hurt })
}

///|
fn Tactics::show_building(
  self : Tactics,
  id : Int32,
  kind : @sim.UnitKind,
  cell : Int32,
  side : @sim.Side,
) -> Unit {
  let (x, y) = self.board().point(self.reel.middle(cell))
  self.reel.enter(id, side, kind, cell, @sim.full_hp)
  self.fx.burst(x, y, team_color(side), count=12)
  if side == Red {
    self.log.push("\{unit_name(kind)}を作った")
  }
  @kit.play(Coin)
}

///|
fn Tactics::show_turn(self : Tactics, side : @sim.Side, gain : Int32) -> Unit {
  // The middle of the board, for news about the whole battle.
  let (x, y) = (368.0, 230.0)
  let (title, sound) : (String, @kit.Sound) = match side {
    Blue => ("あなたの番", Start)
    Red => ("敵の番", Tick)
  }
  if side == Red {
    self.log.clear()
  }
  self.fx.pop(x, y, title, team_color(side), size=3.0)
  if side == Blue && gain > 0 {
    self.fx.pop(x, y + 62.0, "収入 +\{gain}", @kit.gold, size=2.0)
  }
  @kit.play(sound)
}

///|
fn Tactics::show_repair(self : Tactics, id : Int32, hp : Int32) -> Unit {
  guard self.reel.find(id) is Some(actor) else { return }
  let (x, y) = self.board().point((actor.x, actor.y))
  self.fx.pop(x, y - 24.0, "+\{hp - actor.hp}", @kit.good)
  actor.hp = hp
}
