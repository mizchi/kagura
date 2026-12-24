///|
/// What a volley would do, ours and theirs, by running the shields ahead.

///|
/// Guns that would fire now.
pub fn Battle::ready_guns(self : Battle) -> Array[Int32] {
  Array::makei(self.ship.guns.length(), i => i).filter(i => {
    self.ship.gun_fed(i) && self.ship.guns[i].ready()
  })
}

///|
/// Shells of these guns in the order they fly: the wave first, so that it opens
/// the shield for the rest.
fn Battle::volley(self : Battle, guns : Array[Int32]) -> Array[Shell] {
  let first : Array[Shell] = []
  let rest : Array[Shell] = []
  for i in guns {
    let stats = self.ship.guns[i].kind.stats()
    for _ in 0..<stats.shots {
      if stats.shell == Wave {
        first.push(stats.shell)
      } else {
        rest.push(stats.shell)
      }
    }
  }
  [..first, ..rest]
}

///|
/// What a volley would do.
#derive(Eq, Debug)
pub(all) struct Forecast {
  /// Shells that can hurt the hull.
  shells : Int32
  /// Stopped by the shield.
  blocked : Int32
  /// Hull the rest take off, if none is dodged.
  damage : Int32
}

///|
/// What these guns would do if they fired `wait` ticks from now. Ours already
/// in the air are met first.
pub fn Battle::forecast(
  self : Battle,
  guns : Array[Int32],
  wait~ : Int32 = 0,
) -> Forecast {
  let barrier = self.foe.barrier.copy()
  let limit = self.foe.shield_limit()
  let mut now = 0
  fn reach(at : Int32) {
    while now < at {
      barrier.pass(limit, 1.0)
      now += 1
    }
  }

  for shot in self.shots {
    if shot.ours {
      reach(shot.left)
      barrier.meet(shot.shell) |> ignore
    }
  }
  let mut shells = 0
  let mut blocked = 0
  let mut damage = 0
  let bonus = if self.target == Some(Magazine) { 1 } else { 0 }
  for i, shell in self.volley(guns) {
    reach(wait + flight + i * stagger)
    let stopped = barrier.meet(shell)
    if shell.damage() > 0 {
      shells += 1
      if stopped {
        blocked += 1
      } else {
        damage += shell.damage() + bonus
      }
    }
  }
  { shells, blocked, damage, }
}

///|
/// The guns that have power, and the ticks until all of them are loaded.
pub fn Battle::full_volley(self : Battle) -> (Array[Int32], Int32) {
  let speed = self.ship.load_speed()
  let guns : Array[Int32] = []
  let mut wait = 0
  for i, gun in self.ship.guns {
    if self.ship.gun_fed(i) {
      guns.push(i)
      let left = (gun.kind.stats().load.to_double() - gun.load) / speed
      wait = wait.max(left.ceil().to_int())
    }
  }
  (guns, wait)
}

///|
/// How many shells of an aimed enemy gun our shield would let through. Whatever
/// arrives before them uses up the shield first.
pub fn Battle::threat(self : Battle, gun : FoeGun) -> Int32 {
  if gun.stats.shell.ignores_shield() {
    return gun.stats.count
  }
  // Arrival, shell, and whether it comes from this gun.
  let coming : Array[(Int32, Shell, Bool)] = []
  for shot in self.shots {
    if !shot.ours {
      coming.push((shot.left, shot.shell, false))
    }
  }
  for other in self.foe.guns {
    for i in 0..<other.stats.count {
      coming.push(
        (
          self.foe.ticks_left(other) + other.stats.shell.flight() + i * stagger,
          other.stats.shell,
          physical_equal(other, gun),
        ),
      )
    }
  }
  coming.sort_by((a, b) => a.0 - b.0)
  let barrier = self.ship.barrier.copy()
  let limit = self.ship.room(Shield).working()
  let speed = self.ship.refill_speed()
  let mut now = 0
  let mut through = 0
  for entry in coming {
    while now < entry.0 {
      barrier.pass(limit, speed)
      now += 1
    }
    if !barrier.meet(entry.1) && entry.2 {
      through += 1
    }
  }
  through
}
