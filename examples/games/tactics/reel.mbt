///|
/// A unit as drawn. The rules resolve an order at once; these catch up with
/// them one event at a time, so the player sees every step in order.
priv struct Actor {
  id : Int32
  side : @sim.Side
  kind : @sim.UnitKind
  /// In cells, fractional while walking.
  mut x : Double
  mut y : Double
  mut hp : Int32
  /// Steps left of the flash after a hit.
  mut hurt : Int32
}

///|
priv struct Reel {
  actors : Array[Actor]
  owners : Array[@sim.Side?]
  claims : Array[Int32]
  queue : Array[@sim.Event]
  mut width : Int32
  /// Steps into the first event of `queue`.
  mut age : Int32
}

///|
fn Reel::new(world : @sim.World) -> Reel {
  let reel = {
    actors: [],
    owners: [],
    claims: [],
    queue: [],
    width: world.width,
    age: 0,
  }
  reel.reset(world)
  reel
}

///|
/// Show the world as it is, except for what the queued events will show.
fn Reel::reset(self : Reel, world : @sim.World) -> Unit {
  self.queue.clear()
  self.age = 0
  self.width = world.width
  self.actors.clear()
  for unit in world.units {
    self.actors.push(
      self.actor(unit.id, unit.side, unit.kind, unit.cell, unit.hp),
    )
  }
  self.owners.clear()
  self.owners.append(world.owners)
  self.claims.clear()
  self.claims.append(world.claims)
  self.load(world)
}

///|
fn Reel::actor(
  self : Reel,
  id : Int32,
  side : @sim.Side,
  kind : @sim.UnitKind,
  cell : Int32,
  hp : Int32,
) -> Actor {
  let (x, y) = self.at(cell)
  { id, side, kind, x, y, hp, hurt: 0, }
}

///|
fn Reel::at(self : Reel, cell : Int32) -> (Double, Double) {
  ((cell % self.width).to_double(), (cell / self.width).to_double())
}

///|
fn Reel::load(self : Reel, world : @sim.World) -> Unit {
  self.queue.append(world.events)
  world.events.clear()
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
fn Reel::put_back(self : Reel, world : @sim.World, unit : @sim.Troop) -> Unit {
  if self.find(unit.id) is Some(actor) {
    let (x, y) = world.spot(unit.cell)
    actor.x = x.to_double()
    actor.y = y.to_double()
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
/// Steps the enemy's unit is pointed out before it starts.
let lead_in : Int32 = 10

///|
fn Reel::length(self : Reel, event : @sim.Event) -> Int32 {
  match event {
    Moved(id, path) =>
      match self.find(id) {
        Some(actor) => {
          let (x, y) = self.at(path[path.length() - 1])
          if actor.x == x && actor.y == y && self.age == 0 {
            // The player already watched this walk while choosing.
            0
          } else {
            let lead = if actor.side == Red { lead_in } else { 0 }
            lead + (path.length() - 1) * pace(actor.side)
          }
        }
        None => 0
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
/// Play one step of the first queued event.
fn Tactics::advance_reel(self : Tactics) -> Unit {
  let reel = self.reel
  guard reel.queue.get(0) is Some(event) else { return }
  let length = reel.length(event)
  if reel.age == 0 {
    self.open(event)
  }
  if event is Moved(id, path) && reel.find(id) is Some(actor) && length > 0 {
    let lead = if actor.side == Red { lead_in } else { 0 }
    let walked = (reel.age + 1 - lead).max(0)
    let leg = (walked / pace(actor.side)).min(path.length() - 1)
    let (ax, ay) = reel.at(path[leg])
    let (bx, by) = reel.at(path[(leg + 1).min(path.length() - 1)])
    let part = (walked % pace(actor.side)).to_double() /
      pace(actor.side).to_double()
    actor.x = ax + (bx - ax) * part
    actor.y = ay + (by - ay) * part
  }
  if event is Struck(_, target, damage, _) && reel.age == blow {
    self.land(target, damage)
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
  let (x, y) = self.center(actor.x, actor.y)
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
  let reel = self.reel
  fn center(cell : Int32) {
    let (x, y) = reel.at(cell)
    self.center(x, y)
  }

  match event {
    Moved(id, path) =>
      if reel.find(id) is Some(actor) {
        reel.claims[path[0]] = self.world.claims[path[0]]
        if actor.side == Red {
          @kit.play(Tick, pitch=0.7)
        }
      }
    Struck(from, to, damage, answer) =>
      if reel.find(from) is Some(attacker) && reel.find(to) is Some(target) {
        @kit.play(
          Shoot,
          pitch=if attacker.kind == Infantry { 1.4 } else { 0.6 },
        )
        if !answer && attacker.side == Red {
          self.log.push(
            "\{unit_name(attacker.kind)}→\{unit_name(target.kind)} -\{damage}",
          )
        }
      }
    Fell(id) => {
      if reel.find(id) is Some(actor) {
        let (x, y) = self.center(actor.x, actor.y)
        self.fx.burst(x, y, team_color(actor.side), count=22, speed=3.6)
        let cell = self.world.cell_at(actor.x.to_int(), actor.y.to_int())
        reel.claims[cell] = self.world.claims[cell]
        @kit.play(Hurt)
      }
      reel.actors.retain(actor => actor.id != id)
    }
    Claimed(id, cell, left) => {
      let (x, y) = center(cell)
      reel.claims[cell] = left
      self.fx.pop(x, y - 28.0, "占領 残り\{left}", @kit.gold)
      if left > 0 && reel.find(id) is Some(actor) && actor.side == Red {
        self.log.push("\{terrain_name(self.world.terrain[cell])}を占領中")
      }
      @kit.play(Place)
    }
    Taken(_, cell, side) => {
      let (x, y) = center(cell)
      reel.owners[cell] = Some(side)
      reel.claims[cell] = self.world.claims[cell]
      let place = terrain_name(self.world.terrain[cell])
      self.fx.burst(x, y, team_color(side), count=20)
      self.fx.pop(
        x,
        y - 28.0,
        "\{place}を占領",
        team_color(side),
        size=if self.world.terrain[cell] == Base { 2.0 } else { 1.0 },
      )
      if side == Red {
        self.log.push("\{place}を占領した")
      }
      @kit.play(if side == Blue { LevelUp } else { Hurt })
    }
    Built(id, kind, cell, side) => {
      let (x, y) = center(cell)
      if reel.find(id) is None {
        reel.actors.push(reel.actor(id, side, kind, cell, @sim.full_hp))
      }
      self.fx.burst(x, y, team_color(side), count=12)
      if side == Red {
        self.log.push("\{unit_name(kind)}を作った")
      }
      @kit.play(Coin)
    }
    Began(side, gain) => {
      if side == Red {
        self.log.clear()
      }
      let (x, y) = (368.0, 230.0)
      self.fx.pop(
        x,
        y,
        if side == Blue {
          "あなたの番"
        } else {
          "敵の番"
        },
        team_color(side),
        size=3.0,
      )
      if side == Blue && gain > 0 {
        self.fx.pop(x, y + 62.0, "収入 +\{gain}", @kit.gold, size=2.0)
      }
      @kit.play(if side == Blue { Start } else { Tick })
    }
    Repaired(id, hp) =>
      if reel.find(id) is Some(actor) {
        let (x, y) = self.center(actor.x, actor.y)
        self.fx.pop(x, y - 24.0, "+\{hp - actor.hp}", @kit.good)
        actor.hp = hp
      }
  }
}
