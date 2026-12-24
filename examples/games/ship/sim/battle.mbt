///|
pub struct Shot {
  shell : Shell
  ours : Bool
  target : Part
  /// Ticks to arrival; more than the shell's flight while it waits its turn.
  mut left : Int32
}

///|
pub struct Raider {
  id : Int32
  mut hp : Double
  mut room : Part
  priv mut wrecking : Int32
}

///|
/// What happened during the last steps, for sound and effects. The view drains
/// it; the rules never read it.
#derive(Debug)
pub(all) enum Event {
  Launched(Bool, Shell)
  Blocked(Bool)
  Dodged(Bool, Part)
  Struck(Bool, Part, Shell)
  /// Fire, water or raiders broke a pip of ours or took hull.
  Worn(Part, Bool)
  Mended(Part)
  Doused(Part)
  Patched(Part)
  Boarded(Part)
  Repelled(Part)
  Fallen(Role)
  Aimed(Part)
  Desperate
}

///|
#derive(Eq, Debug)
pub(all) enum Outcome {
  Fighting
  Won
  Escaped
  Sunk
}

///|
pub struct Battle {
  ship : Ship
  foe : Foe
  mut target : Part?
  shots : Array[Shot]
  raiders : Array[Raider]
  events : Array[Event]
  mut outcome : Outcome
  /// Ticks since the first shot could be aimed.
  mut clock : Int32
  /// Hull lost to each cause, in the order of `causes`.
  taken : Array[Int32]
  priv rng : @random.Rng
  priv mut next_id : Int32
}

///|
fn Battle::new(
  ship : Ship,
  kind : FoeKind,
  bounty~ : Bool = false,
  rng~ : @random.Rng,
) -> Battle {
  ship.make_ready()
  {
    ship,
    foe: Foe::new(kind, bounty~, rng~),
    target: None,
    shots: [],
    raiders: [],
    events: [],
    outcome: Fighting,
    clock: 0,
    taken: causes.map(_ => 0),
    rng,
    next_id: 0,
  }
}

///|
pub fn Battle::aim(self : Battle, part : Part) -> Bool {
  if self.foe.room(part) is None {
    return false
  }
  self.target = Some(part)
  true
}

///|
/// Why this gun cannot fire, or "" when it can.
pub fn Battle::fire_problem(self : Battle, index : Int32) -> String {
  let gun = self.ship.guns[index]
  if self.outcome != Fighting {
    "戦いは終わりました。"
  } else if self.target is None {
    "先に、敵の船の部屋をクリックして狙いを決めます。"
  } else if !self.ship.gun_fed(index) {
    if self.ship.room(Guns).damage > 0 {
      "砲室が壊れていて、この砲は動きません。"
    } else {
      "この砲には動力が届いていません。"
    }
  } else if !gun.ready() {
    "まだ装填の途中です。"
  } else {
    ""
  }
}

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
/// Fire these guns together at the target. Returns how many shells left.
pub fn Battle::fire(self : Battle, guns : Array[Int32]) -> Int32 {
  guard self.target is Some(target) && self.outcome == Fighting else {
    return 0
  }
  let guns = guns.filter(i => self.fire_problem(i) == "")
  let shells = self.volley(guns)
  for i, shell in shells {
    self.shots.push({ shell, ours: true, target, left: flight + i * stagger, })
    self.events.push(Launched(true, shell))
  }
  for i in guns {
    self.ship.guns[i].load = 0.0
  }
  shells.length()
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

///|
pub fn Battle::escape_problem(self : Battle) -> String {
  if self.foe.kind == Flagship {
    "港の入口をふさがれています。この船からは逃げられません。"
  } else if self.ship.escape < 100.0 {
    "まだ逃げる準備ができていません。機関に動力を入れると早くたまります。"
  } else {
    ""
  }
}

///|
/// Leave without the reward.
pub fn Battle::flee(self : Battle) -> Bool {
  if self.outcome != Fighting || self.escape_problem() != "" {
    return false
  }
  self.outcome = Escaped
  true
}

///|
fn Battle::lose_hull(self : Battle, amount : Int32, cause : Cause) -> Unit {
  let amount = amount.min(self.ship.hull)
  self.ship.hull -= amount
  self.taken[causes.search(cause).unwrap()] += amount
}

///|
pub fn Battle::step(self : Battle) -> Unit {
  if self.outcome != Fighting {
    return
  }
  self.clock += 1
  self.run_ship()
  self.run_crew()
  self.run_hazards()
  self.run_raiders()
  self.run_foe()
  self.run_shots()
  if self.ship.hull <= 0 {
    self.outcome = Sunk
  } else if self.foe.hull <= 0 {
    self.outcome = Won
  }
}

///|
fn Battle::run_ship(self : Battle) -> Unit {
  let ship = self.ship
  ship.barrier.pass(ship.room(Shield).working(), ship.refill_speed())
  let speed = ship.load_speed()
  for i, gun in ship.guns {
    if ship.gun_fed(i) {
      gun.load = (gun.load + speed).min(gun.kind.stats().load.to_double())
    }
  }
  if self.foe.kind != Flagship {
    ship.escape = (ship.escape + ship.escape_speed()).min(100.0)
  }
}

///|
fn Battle::run_foe(self : Battle) -> Unit {
  let foe = self.foe
  foe.barrier.pass(foe.shield_limit(), 1.0)
  for room in foe.rooms {
    if room.fire > 0.0 {
      room.scorch += 1
      if room.scorch >= 200 {
        room.scorch = 0
        if room.damage < room.level && room.part != Magazine {
          room.damage += 1
        } else {
          foe.hull -= 1
        }
      }
    }
  }
  foe.mend()
  if foe.kind == Flagship && !foe.desperate && foe.hull * 2 <= foe.max_hull {
    foe.desperate = true
    foe.guns.push({
      stats: { shell: Boat, count: 1, period: 1080, },
      load: 540.0,
      target: self.rng.pick(our_parts),
    })
    self.events.push(Desperate)
  }
  let speed = foe.load_speed()
  for gun in foe.guns {
    let aimed = gun.aiming()
    gun.load += speed
    if !aimed && gun.aiming() {
      self.events.push(Aimed(gun.target))
    }
    if gun.load >= gun.stats.period.to_double() {
      for i in 0..<gun.stats.count {
        self.shots.push({
          shell: gun.stats.shell,
          ours: false,
          target: gun.target,
          left: gun.stats.shell.flight() + i * stagger,
        })
        self.events.push(Launched(false, gun.stats.shell))
      }
      gun.load = 0.0
      gun.target = self.rng.pick(our_parts)
    }
  }
}

///|
fn Battle::run_shots(self : Battle) -> Unit {
  for shot in self.shots {
    shot.left -= 1
    if shot.left == 0 {
      if shot.ours {
        self.hit_foe(shot)
      } else {
        self.hit_ship(shot)
      }
    }
  }
  self.shots.retain(shot => shot.left > 0)
}

///|
/// Whether a shell misses. A side that cannot dodge uses up no random number.
fn Battle::dodged(self : Battle, percent : Int32) -> Bool {
  percent > 0 && self.rng.percent(percent)
}

///|
fn Battle::hit_foe(self : Battle, shot : Shot) -> Unit {
  let foe = self.foe
  // The wave is wide: it cannot be dodged.
  if shot.shell != Wave && self.dodged(foe.dodge()) {
    self.events.push(Dodged(true, shot.target))
    return
  }
  if foe.barrier.meet(shot.shell) {
    self.events.push(Blocked(true))
    return
  }
  self.events.push(Struck(true, shot.target, shot.shell))
  if shot.shell == Wave {
    return
  }
  guard foe.room(shot.target) is Some(room) else { return }
  foe.hull -= shot.shell.damage() +
    (if shot.target == Magazine { 1 } else { 0 })
  // The magazine does nothing for them, so there is nothing to break.
  if room.part != Magazine {
    room.wreck(shot.shell.wreck())
  }
  if shot.shell == Blaze {
    room.fire = 100.0
  }
}

///|
fn Battle::hit_ship(self : Battle, shot : Shot) -> Unit {
  let ship = self.ship
  if self.dodged(ship.dodge()) {
    self.events.push(Dodged(false, shot.target))
    return
  }
  if ship.barrier.meet(shot.shell) {
    self.events.push(Blocked(false))
    return
  }
  self.events.push(Struck(false, shot.target, shot.shell))
  let room = ship.room(shot.target)
  if shot.shell == Boat {
    self.board(shot.target)
    return
  }
  let cause = if shot.shell == Torpedo { Torpedoes } else { Shells }
  self.lose_hull(shot.shell.damage(), cause)
  room.wreck(shot.shell.wreck())
  for sailor in ship.crew {
    if sailor.at(shot.target) {
      self.hurt(sailor, 12.0)
    }
  }
  match shot.shell {
    Blaze => room.fire = room.fire.max(35.0)
    Borer => room.hole = 100.0
    _ => ()
  }
}

///|
fn Room::wreck(self : Room, pips : Int32) -> Unit {
  self.damage = (self.damage + pips).min(self.level)
  self.mended = 0.0
}
