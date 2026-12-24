///|
/// How a trade of blows with one enemy goes.
pub(all) struct Duel {
  /// Hits to bring it down: with the best rolls, and with the worst.
  fewest : Int32
  most : Int32
  /// Its hits the player is sure to survive, plus one.
  blows : Int32
}

///|
/// Largest wound one hit of this kind can give the player now.
pub fn World::worst_wound(self : World, kind : MonsterKind) -> Int32 {
  (kind.stats().high - self.armor).max(1)
}

///|
fn rounds(hp : Int32, damage : Int32) -> Int32 {
  (hp + damage - 1) / damage
}

///|
pub fn World::duel(self : World, monster : Monster) -> Duel {
  let (low, high) = self.attack_range()
  let armor = monster.kind.stats().armor
  // A sleeper takes the first hit twice as hard.
  let first = if monster.mood is Asleep { 2 } else { 1 }
  fn hits(damage : Int32) -> Int32 {
    let left = monster.hp - (damage * first - armor).max(1)
    1 + (if left > 0 { rounds(left, (damage - armor).max(1)) } else { 0 })
  }

  {
    fewest: hits(high),
    most: hits(low),
    blows: rounds(self.hp, self.worst_wound(monster.kind)),
  }
}

///|
/// Worst total wound before the player's next turn, if they stand at `at`.
pub fn World::threat(self : World, at : Int32) -> Int32 {
  let floor = self.floor()
  let mut sum = 0
  for monster in self.foes() {
    let far = gap(monster.at, at)
    let lands = match monster.kind {
      Ogre | Guardian => monster.ready && far <= 1
      Archer => monster.ready && floor.sees(monster.at, at, reach=self.sight())
      // A runner closes one cell and still has time to bite.
      _ => far <= 1 || (monster.pace() <= 5 && far <= 2)
    }
    if lands {
      sum += self.worst_wound(monster.kind)
    }
  }
  sum
}

///|
priv struct Side {
  mut hp : Double
  /// Wound per turn while it can reach the player.
  bite : Double
  /// Damage the player deals to it per hit.
  taken : Double
  /// Turns until it is beside the player.
  arrival : Int32
  ranged : Bool
  brute : Bool
  /// Slow enough to be fought in and out of its reach.
  dodged : Bool
}

///|
fn World::side(self : World, monster : Monster) -> Side {
  let stats = monster.kind.stats()
  let (low, high) = self.attack_range()
  let mean = ((stats.low + stats.high).to_double() / 2.0 -
  self.armor.to_double()).max(1.0)
  let bite = match monster.kind {
    // Every other turn goes into raising, aiming or fluttering.
    Ogre | Guardian | Archer => mean / 2.0
    Bat => mean * 0.6
    Spider => mean + 1.0
    _ => mean
  }
  {
    hp: monster.hp.to_double(),
    bite,
    taken: ((low + high).to_double() / 2.0 - stats.armor.to_double()).max(1.0),
    arrival: (gap(monster.at, self.at) - 1).max(0) * monster.pace().min(10) / 10,
    ranged: monster.kind == Archer,
    brute: monster.kind.is_brute(),
    dodged: monster.kind.is_brute() && monster.pace() >= 10,
  }
}

///|
/// Hit points left after fighting these enemies to the end with average rolls;
/// 0 or less means the player falls first. In a lane they come one at a time.
fn World::outlook_of(
  self : World,
  foes : Array[Monster],
  lane~ : Bool,
) -> Int32 {
  let sides = foes.map(monster => self.side(monster))
  // Brutes last: they are slow to hit and the others are not.
  sides.sort_by((a, b) => {
    if a.brute != b.brute {
      if a.brute {
        1
      } else {
        -1
      }
    } else {
      a.arrival - b.arrival
    }
  })
  let sweep = self.weapon.kind == Axe && !lane
  let mut hp = self.hp.to_double() - self.poison.to_double()
  let mut turn = 0
  while turn < 120 && hp > 0.0 {
    let alive = sides.filter(side => side.hp > 0.0)
    if alive.length() == 0 {
      break
    }
    let near = alive.filter(side => side.arrival <= turn)
    // Alone in front it is fought in and out: three turns a hit, no wound.
    let dance = near.length() > 0 &&
      near[0].dodged &&
      (lane || alive.length() == 1) &&
      !alive.iter().any(side => side.ranged)
    if near.length() > 0 {
      if dance {
        near[0].hp -= near[0].taken / 3.0
      } else if sweep {
        for side in near {
          side.hp -= side.taken
        }
      } else {
        near[0].hp -= near[0].taken
      }
    }
    if !dance {
      let mut front = 0
      for side in near {
        if side.hp > 0.0 && !side.ranged {
          front += 1
          if !lane || front == 1 {
            hp -= side.bite
          }
        }
      }
      for side in alive {
        if side.ranged && side.hp > 0.0 {
          hp -= side.bite
        }
      }
    }
    turn += 1
  }
  hp.floor().to_int()
}

///|
/// Hit points left if the player fights everyone awake in view right here.
pub fn World::outlook(self : World) -> Int32 {
  self.outlook_of(self.foes(), lane=self.floor().openness(self.at) <= 2)
}

///|
#derive(Eq, Debug)
pub(all) enum Danger {
  Calm
  /// A fight, but one the player should win.
  Fair
  /// Fighting on here loses, or two more turns could.
  Grave
  /// The very next turn could be the last.
  Lethal
}

///|
pub fn World::danger(self : World) -> Danger {
  if self.foes().length() == 0 {
    return Calm
  }
  let now = self.threat(self.at)
  if now >= self.hp {
    Lethal
  } else if now * 2 >= self.hp || self.outlook() <= 0 {
    Grave
  } else {
    Fair
  }
}
