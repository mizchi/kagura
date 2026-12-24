///|
pub struct FoeGun {
  stats : FoeGunStats
  mut load : Double
  /// Chosen when loading starts, shown to the player near the end.
  mut target : Part
}

///|
pub struct Foe {
  kind : FoeKind
  /// A tougher ship with a price on it.
  bounty : Bool
  mut hull : Int32
  max_hull : Int32
  rooms : Array[Room]
  barrier : Barrier
  guns : Array[FoeGun]
  /// The flagship sends boats once it is badly hurt.
  mut desperate : Bool
}

///|
/// Pips of an enemy gun room.
let foe_pips : Int32 = 2

///|
/// Ticks for one of its shield layers to return: less than any of our guns needs
/// to load, so shells fired apart meet a whole shield each time.
let foe_refill : Int32 = 55

///|
fn Foe::new(kind : FoeKind, bounty~ : Bool, rng~ : @random.Rng) -> Foe {
  let stats = kind.stats()
  let hull = if bounty { stats.hull * 13 / 10 } else { stats.hull }
  let shield = stats.shield + (if bounty { 1 } else { 0 })
  let rooms = [Room::new(Guns, foe_pips, foe_pips), Room::new(Magazine, 1, 1)]
  if stats.shield > 0 {
    rooms.push(Room::new(Shield, shield, shield))
  }
  if stats.dodge > 0 {
    rooms.push(Room::new(Engine, 1, 1))
  }
  {
    kind,
    bounty,
    hull,
    max_hull: hull,
    rooms,
    barrier: Barrier::new(if stats.shield > 0 { shield } else { 0 }, foe_refill),
    guns: stats.guns.map(gun => {
      stats: gun,
      load: gun.period.to_double() * 0.1,
      target: rng.pick(our_parts),
    }),
    desperate: false,
  }
}

///|
/// Rooms of ours that can be hit.
pub let our_parts : Array[Part] = [Guns, Shield, Engine, Workshop, Sickbay]

///|
pub fn Foe::room(self : Foe, part : Part) -> Room? {
  self.rooms.iter().find_first(room => room.part == part)
}

///|
pub fn Foe::shield_limit(self : Foe) -> Int32 {
  match self.room(Shield) {
    Some(room) => room.working()
    None => 0
  }
}

///|
/// Chance that it dodges, in percent.
pub fn Foe::dodge(self : Foe) -> Int32 {
  match self.room(Engine) {
    Some(room) if room.working() > 0 => self.kind.stats().dodge
    _ => 0
  }
}

///|
/// How fast its guns load: 1.0 when unhurt. Hits on the gun room slow it down but
/// never silence it, or aiming anywhere else would be a mistake.
pub fn Foe::load_speed(self : Foe) -> Double {
  guard self.room(Guns) is Some(room) else { return 0.0 }
  let whole = if self.bounty { 1.15 } else { 1.0 }
  whole * [1.0, 0.7, 0.5][room.damage.min(2)]
}

///|
/// Ticks until this gun fires at its present speed.
pub fn Foe::ticks_left(self : Foe, gun : FoeGun) -> Int32 {
  ((gun.stats.period.to_double() - gun.load) / self.load_speed())
  .ceil()
  .to_int()
  .max(0)
}

///|
pub fn FoeGun::aiming(self : FoeGun) -> Bool {
  self.load >= (self.stats.period - aim_warning).to_double()
}

///|
/// A fire breaks the room, then takes hull.
fn Foe::burn(self : Foe) -> Unit {
  for room in self.rooms {
    if room.fire <= 0.0 {
      continue
    }
    room.scorch += 1
    if room.scorch >= 200 {
      room.scorch = 0
      if room.damage < room.level && room.part != Magazine {
        room.damage += 1
      } else {
        self.hull -= 1
      }
    }
  }
}

///|
/// Its crew puts out fires and mends one pip at a time, guns first.
fn Foe::mend(self : Foe) -> Unit {
  for room in self.rooms {
    if room.fire > 0.0 {
      room.fire -= 0.2
      return
    }
  }
  for room in self.rooms {
    if room.damage > 0 {
      room.mended += 100.0 / foe_mend_ticks
      if room.mended >= 100.0 {
        room.mended = 0.0
        room.damage -= 1
      }
      return
    }
  }
}

///|
let foe_mend_ticks : Double = 480.0
