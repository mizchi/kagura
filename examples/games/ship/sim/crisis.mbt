///|
/// Everything that goes wrong on board, and the hands that put it right.

///|
fn Battle::hurt(self : Battle, sailor : Sailor, amount : Double) -> Unit {
  if !sailor.up() {
    return
  }
  sailor.hp = (sailor.hp - amount).max(0.0)
  if !sailor.up() {
    sailor.route.clear()
    sailor.walked = 0
    sailor.down = down_ticks
    self.events.push(Fallen(sailor.role))
  }
}

///|
fn Role::repair(self : Role) -> Double {
  if self == Fitter {
    1.5
  } else {
    1.0
  }
}

///|
fn Role::strength(self : Role) -> Double {
  if self == Deckhand {
    1.6
  } else {
    1.0
  }
}

///|
/// Each hand walks, or does the most urgent thing in the room: raiders, fire,
/// leak, broken pips. With nothing to do they man the room.
fn Battle::run_crew(self : Battle) -> Unit {
  let ship = self.ship
  let factor = ship.repair_factor()
  for sailor in ship.crew {
    if !sailor.up() {
      sailor.down -= 1
      if sailor.down <= 0 {
        sailor.hp = 40.0
      }
      continue
    }
    if sailor.route.length() > 0 {
      sailor.walked += 1
      if sailor.walked >= walk_ticks {
        sailor.walked = 0
        sailor.room = sailor.route.remove(0)
      }
      continue
    }
    let here = sailor.room
    if self.raiders.iter().find_first(raider => raider.room == here)
      is Some(raider) {
      raider.hp -= 0.2 * sailor.role.strength()
      continue
    }
    let room = ship.room(here)
    let work = factor * sailor.role.repair()
    if room.fire > 0.0 {
      room.fire -= 0.45 * work
      if room.fire <= 0.0 {
        room.fire = 0.0
        room.scorch = 0
        self.events.push(Doused(here))
      }
    } else if room.hole > 0.0 {
      room.hole -= 0.35 * work
      if room.hole <= 0.0 {
        room.hole = 0.0
        self.events.push(Patched(here))
      }
    } else if room.damage > 0 {
      room.mended += 0.3 * work
      if room.mended >= 100.0 {
        room.mended = 0.0
        room.damage -= 1
        self.events.push(Mended(here))
      }
    } else if here == Sickbay && room.working() > 0 {
      sailor.hp = (sailor.hp + 0.2).min(100.0)
    }
  }
}

///|
/// Break a pip, or hull when there is none left to break.
fn Battle::wear(self : Battle, room : Room, cause : Cause) -> Unit {
  if room.damage < room.level {
    room.damage += 1
    self.events.push(Worn(room.part, false))
  } else {
    self.lose_hull(1, cause)
    self.events.push(Worn(room.part, true))
  }
}

///|
/// Ticks a fire needs to break a pip, and a flooded room to cost hull.
let scorch_ticks : Int32 = 240

///|
let soak_ticks : Int32 = 300

///|
fn Battle::run_hazards(self : Battle) -> Unit {
  let ship = self.ship
  let mut spread : Part? = None
  for room in ship.rooms {
    if room.fire > 0.0 {
      let small = room.fire < 100.0
      room.fire = (room.fire + 0.07).min(100.0)
      if small && room.fire >= 100.0 {
        spread = Some(room.part)
      }
      room.scorch += 1
      if room.scorch >= scorch_ticks {
        room.scorch = 0
        self.wear(room, Fires)
      }
      for sailor in ship.crew {
        if sailor.at(room.part) {
          self.hurt(sailor, 0.06)
        }
      }
      // Water puts a fire out.
      if room.water >= flooded {
        room.fire = 0.0
        self.events.push(Doused(room.part))
      }
    }
    if room.hole > 0.0 {
      room.water = (room.water + 0.1).min(100.0)
    } else if room.water > 0.0 {
      room.water = (room.water - 0.25).max(0.0)
    }
    if room.water >= 100.0 {
      room.soaked += 1
      if room.soaked >= soak_ticks {
        room.soaked = 0
        self.lose_hull(1, Leaks)
        self.events.push(Worn(room.part, true))
      }
    } else {
      room.soaked = 0
    }
  }
  // A full-grown fire jumps to one neighbor, then starts growing again.
  if spread is Some(part) {
    let room = ship.room(part)
    let next = ship.room(self.rng.pick(part.doors()))
    if next.fire <= 0.0 && next.water < flooded {
      next.fire = 20.0
    }
    room.fire = 60.0
  }
}

///|
fn Battle::board(self : Battle, part : Part) -> Unit {
  for _ in 0..<2 {
    self.raiders.push({ id: self.next_id, hp: 60.0, room: part, wrecking: 0, })
    self.next_id += 1
  }
  self.events.push(Boarded(part))
}

///|
/// Raiders fight whoever is there, else wreck the room and move on.
fn Battle::run_raiders(self : Battle) -> Unit {
  let ship = self.ship
  for raider in self.raiders {
    if raider.hp <= 0.0 {
      self.events.push(Repelled(raider.room))
      continue
    }
    if ship.crew.iter().find_first(sailor => sailor.at(raider.room))
      is Some(sailor) {
      self.hurt(sailor, 0.11)
      continue
    }
    raider.wrecking += 1
    if raider.wrecking >= 260 {
      raider.wrecking = 0
      let room = ship.room(raider.room)
      self.wear(room, Raids)
      if room.damage >= room.level {
        raider.room = self.rng.pick(raider.room.doors())
      }
    }
  }
  self.raiders.retain(raider => raider.hp > 0.0)
}
