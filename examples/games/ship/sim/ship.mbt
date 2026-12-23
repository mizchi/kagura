///|
pub struct Room {
  part : Part
  /// Pips: the power it can use, and the hits that stop it.
  mut level : Int32
  /// Power sent here. Each broken pip wastes one, so every hit costs something,
  /// and more power can make up for it.
  mut power : Int32
  mut damage : Int32
  /// Progress on the next broken pip, 0 to 100.
  mut mended : Double
  /// 0 to 100; burning above 0.
  mut fire : Double
  priv mut scorch : Int32
  /// Size of the hole, 100 when fresh.
  mut hole : Double
  mut water : Double
  priv mut soaked : Int32
}

///|
fn Room::new(part : Part, level : Int32, power : Int32) -> Room {
  {
    part,
    level,
    power,
    damage: 0,
    mended: 0.0,
    fire: 0.0,
    scorch: 0,
    hole: 0.0,
    water: 0.0,
    soaked: 0,
  }
}

///|
/// Pips that do their job now.
pub fn Room::working(self : Room) -> Int32 {
  if self.water >= flooded {
    0
  } else {
    (self.power - self.damage).max(0)
  }
}

///|
/// Nothing here needs hands.
pub fn Room::calm(self : Room) -> Bool {
  self.fire <= 0.0 && self.hole <= 0.0 && self.damage == 0
}

///|
fn Room::restore(self : Room) -> Unit {
  self.damage = 0
  self.mended = 0.0
  self.fire = 0.0
  self.scorch = 0
  self.hole = 0.0
  self.water = 0.0
  self.soaked = 0
}

///|
/// Layers of water that each stop one shell and come back one at a time. Both
/// ships use it, and so does the forecast, which is why it can be exact.
pub struct Barrier {
  mut layers : Int32
  /// Ticks of progress on the next layer.
  mut refill : Double
  /// Ticks before it starts to come back.
  mut stunned : Int32
  period : Int32
}

///|
fn Barrier::new(layers : Int32, period : Int32) -> Barrier {
  { layers, refill: 0.0, stunned: 0, period, }
}

///|
fn Barrier::copy(self : Barrier) -> Barrier {
  { ..self, }
}

///|
fn Barrier::pass(self : Barrier, limit : Int32, speed : Double) -> Unit {
  if self.layers > limit {
    self.layers = limit
  }
  if self.stunned > 0 {
    self.stunned -= 1
  } else if self.layers < limit {
    self.refill += speed
    if self.refill >= self.period.to_double() {
      self.layers += 1
      self.refill = 0.0
    }
  } else {
    self.refill = 0.0
  }
}

///|
/// A shell reaches the barrier. Returns whether it stops there.
fn Barrier::meet(self : Barrier, shell : Shell) -> Bool {
  if shell.ignores_shield() {
    return false
  }
  self.refill = 0.0
  if shell == Wave {
    self.layers = (self.layers - 2).max(0)
    self.stunned = 240
    return false
  }
  if self.layers > 0 {
    self.layers -= 1
    true
  } else {
    false
  }
}

///|
pub struct Sailor {
  role : Role
  mut hp : Double
  /// The room they are in, or are leaving.
  mut room : Part
  /// Rooms still to walk through.
  route : Array[Part]
  mut walked : Int32
  /// Ticks until they get back up, once they have fallen.
  mut down : Int32
}

///|
/// The fallen come back on their own, so a ship is never left without hands.
let down_ticks : Int32 = 1200

///|
fn Sailor::new(role : Role, room : Part) -> Sailor {
  { role, hp: 100.0, room, route: [], walked: 0, down: 0, }
}

///|
pub fn Sailor::up(self : Sailor) -> Bool {
  self.hp > 0.0
}

///|
/// Where they were sent.
pub fn Sailor::bound_for(self : Sailor) -> Part {
  self.route.last().unwrap_or(self.room)
}

///|
pub fn Sailor::at(self : Sailor, part : Part) -> Bool {
  self.up() && self.route.length() == 0 && self.room == part
}

///|
/// Rooms with a door or a ladder between them.
///
/// ```text
///            Shield  - Guns
///              |         |
/// Engine - Workshop - Sickbay
/// ```
pub fn Part::doors(self : Part) -> Array[Part] {
  match self {
    Guns => [Shield, Sickbay]
    Shield => [Guns, Workshop]
    Engine => [Workshop]
    Workshop => [Engine, Shield, Sickbay]
    Sickbay => [Workshop, Guns]
    Magazine => []
  }
}

///|
/// Shortest way from one room to another, without the start.
fn route(from : Part, to : Part) -> Array[Part] {
  let paths : Array[Array[Part]] = [[from]]
  let seen = [from]
  let mut next = 0
  while next < paths.length() {
    let path = paths[next]
    next += 1
    let here = path[path.length() - 1]
    if here == to {
      return path[1:].to_owned()
    }
    for door in here.doors() {
      if !seen.contains(door) {
        seen.push(door)
        paths.push([..path, door])
      }
    }
  }
  []
}

///|
pub struct Gun {
  kind : GunKind
  mut load : Double
}

///|
pub fn Gun::ready(self : Gun) -> Bool {
  self.load >= self.kind.stats().load.to_double()
}

///|
/// Our ship. It carries over from one battle to the next.
pub struct Ship {
  mut hull : Int32
  max_hull : Int32
  /// Power to share out.
  mut reactor : Int32
  rooms : Array[Room]
  crew : Array[Sailor]
  guns : Array[Gun]
  barrier : Barrier
  /// 0 to 100; full means we can leave.
  mut escape : Double
}

///|
pub let start_hull : Int32 = 30

///|
/// The rooms power can be sent to, in the order of the panel.
pub let powered : Array[Part] = [Guns, Shield, Engine, Workshop]

///|
fn Ship::new() -> Ship {
  let ship : Ship = {
    hull: start_hull,
    max_hull: start_hull,
    reactor: 2,
    rooms: [
      Room::new(Guns, 1, 0),
      // The pump is fitted before the second battle.
      Room::new(Shield, 0, 0),
      Room::new(Engine, 3, 0),
      Room::new(Workshop, 2, 0),
      Room::new(Sickbay, 1, 1),
    ],
    crew: [
      Sailor::new(Gunner, Guns),
      Sailor::new(Fitter, Engine),
      Sailor::new(Deckhand, Shield),
    ],
    guns: [{ kind: Light, load: 0.0, }],
    barrier: Barrier::new(0, 200),
    escape: 0.0,
  }
  ship.share_power()
  ship
}

///|
pub fn Ship::room(self : Ship, part : Part) -> Room {
  self.rooms.iter().find_first(room => room.part == part).unwrap()
}

///|
/// Power every fitted gun needs together.
pub fn Ship::gun_need(self : Ship) -> Int32 {
  self.guns.fold(init=0, (sum, gun) => sum + gun.kind.stats().need)
}

///|
/// Power not sent anywhere.
pub fn Ship::spare(self : Ship) -> Int32 {
  powered.fold(init=self.reactor, (left, part) => left - self.room(part).power)
}

///|
/// Why this room cannot take one more pip, or "" when it can.
pub fn Ship::power_problem(self : Ship, part : Part) -> String {
  let room = self.room(part)
  if room.power >= room.level {
    "この部屋には、これ以上入りません。"
  } else if self.spare() <= 0 {
    "動力が余っていません。ほかの部屋の「-」で減らしてください。"
  } else {
    ""
  }
}

///|
pub fn Ship::add_power(self : Ship, part : Part) -> Bool {
  if self.power_problem(part) != "" {
    return false
  }
  self.room(part).power += 1
  true
}

///|
pub fn Ship::remove_power(self : Ship, part : Part) -> Bool {
  let room = self.room(part)
  if room.power <= 0 {
    return false
  }
  room.power -= 1
  true
}

///|
/// The room the next spare power goes to when nobody decides: guns first, then
/// the others in turn.
pub fn Ship::next_powered(self : Ship) -> Part? {
  let mut best : Part? = None
  let mut rank = 1000
  for i, part in powered {
    let room = self.room(part)
    let here = if part == Guns { 0 } else { room.power * 2 + i }
    if room.power < room.level && here < rank {
      rank = here
      best = Some(part)
    }
  }
  best
}

///|
/// Hand out spare power, so that new power does something even for a player who
/// never opens the panel.
fn Ship::share_power(self : Ship) -> Unit {
  while self.spare() > 0 {
    guard self.next_powered() is Some(part) else { return }
    self.room(part).power += 1
  }
}

///|
/// Fit a gun. It brings the power it needs, so a new gun always works; what the
/// player shares out is whether it should.
fn Ship::add_gun(self : Ship, kind : GunKind) -> Bool {
  if self.guns.length() >= max_guns {
    return false
  }
  self.guns.push({ kind, load: 0.0, })
  self.room(Guns).level = self.gun_need()
  self.reactor += kind.stats().need
  self.share_power()
  true
}

///|
fn Ship::remove_gun(self : Ship, index : Int32) -> Gun {
  let gun = self.guns.remove(index)
  let room = self.room(Guns)
  room.level = self.gun_need()
  room.power = room.power.min(room.level)
  self.reactor -= gun.kind.stats().need
  // Its power may have been lent to other rooms.
  for i = powered.length() - 1; i >= 0; i = i - 1 {
    while self.spare() < 0 && self.remove_power(powered[i]) {

    }
  }
  self.share_power()
  gun
}

///|
/// Whether this gun gets power. Guns are fed in order, so damage and shortage
/// switch off the last ones first.
pub fn Ship::gun_fed(self : Ship, index : Int32) -> Bool {
  let mut need = 0
  for i in 0..<(index + 1) {
    need += self.guns[i].kind.stats().need
  }
  need <= self.room(Guns).working()
}

///|
/// Someone is at work here and not busy with a fire or a leak.
pub fn Ship::manned(self : Ship, part : Part) -> Sailor? {
  if !self.room(part).calm() {
    return None
  }
  self.crew.iter().find_first(sailor => sailor.at(part))
}

///|
pub fn Ship::load_speed(self : Ship) -> Double {
  match self.manned(Guns) {
    Some({ role: Gunner, .. }) => 1.3
    Some(_) => 1.15
    None => 1.0
  }
}

///|
pub fn Ship::refill_speed(self : Ship) -> Double {
  if self.manned(Shield) is Some(_) {
    1.35
  } else {
    1.0
  }
}

///|
/// Chance that a shell misses us, in percent.
pub fn Ship::dodge(self : Ship) -> Int32 {
  let working = self.room(Engine).working()
  if working == 0 {
    return 0
  }
  working * 12 + (if self.manned(Engine) is Some(_) { 6 } else { 0 })
}

///|
/// Escape gauge per tick.
pub fn Ship::escape_speed(self : Ship) -> Double {
  let working = self.room(Engine).working().to_double()
  let hands = if self.manned(Engine) is Some(_) { 1.25 } else { 1.0 }
  working * hands * 100.0 / 2700.0
}

///|
/// How much faster repairs go with power in the workshop.
pub fn Ship::repair_factor(self : Ship) -> Double {
  1.0 + self.room(Workshop).working().to_double() * 0.6
}

///|
/// Send someone to a room. They finish the step they are taking first.
pub fn Sailor::send(self : Sailor, to : Part) -> Unit {
  if !self.up() {
    return
  }
  let started = self.walked > 0 && self.route.length() > 0
  let step = if started { self.route[0] } else { self.room }
  self.route.clear()
  if started {
    self.route.push(step)
  }
  self.route.append(route(step, to))
}

///|
/// Between battles everything but the hull is put right for free.
fn Ship::make_ready(self : Ship) -> Unit {
  for room in self.rooms {
    room.restore()
  }
  for sailor in self.crew {
    sailor.hp = 100.0
    if sailor.route.length() > 0 {
      sailor.room = sailor.bound_for()
      sailor.route.clear()
    }
    sailor.walked = 0
    sailor.down = 0
  }
  self.share_power()
  for gun in self.guns {
    gun.load = gun.kind.stats().load.to_double() * 0.4
  }
  self.barrier.layers = self.room(Shield).working()
  self.barrier.refill = 0.0
  self.barrier.stunned = 0
  self.escape = 0.0
}
