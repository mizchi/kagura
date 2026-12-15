///|
fn Fighter::begin(self : Fighter, m : Move) -> Unit {
  // The action clock advances just before the buffered command is consumed.
  self.follow_from = match (self.motion, m) {
    (Cut(_), Cut(_)) => Some((self.motion, self.tick - 1))
    _ => None
  }
  self.motion = m
  self.tick = 0
}

///|
fn Fighter::walk(self : Fighter, delta : @math3d.Vec3) -> Unit {
  self.pos = self.pos.add(delta)
  self.stride += delta.length() * 3.6
  self.speed = (delta.length() * 16).min(1.0)
}

///|
fn bounded(p : @math3d.Vec3) -> @math3d.Vec3 {
  if p.length() > Radius {
    p.normalize().scale(Radius)
  } else {
    p
  }
}

///|
fn Fighter::in_range(self : Fighter, other : Fighter) -> Bool {
  let d = other.pos.sub(self.pos)
  let m = timing(self.motion)
  d.length() <= m.reach &&
  facing(self.yaw).dot(d.normalize()) >= @math.cos(m.arc)
}

///|
fn Duel::impact(
  self : Duel,
  at : Fighter,
  color : Int32,
  force : Int32,
) -> Unit {
  self.freeze.request(force, replace=true)
  let boss = physical_equal(at, self.warden)
  let attacker = if boss { self.hero } else { self.warden }
  let offset = if at.motion == Guarding {
    // Sparks follow the raised shield, even when the hit pushes the hero back.
    facing(at.yaw).scale(0.71).add(v(0, ShieldHeight, 0))
  } else {
    let front = attacker.pos.sub(at.pos).normalize()
    if boss {
      front.scale(0.59).add(v(0, 1.59, 0))
    } else {
      front.scale(0.35).add(v(0, 1.15, 0))
    }
  }
  self.burst = Some({
    origin: at.pos.add(offset),
    color,
    force,
    cause: attacker.motion,
    age: 0,
  })
}

///|
fn Duel::spend(self : Duel, n : Double) -> Unit {
  self.stamina = (self.stamina - n).max(0.0)
  self.regen = 28
}

///|
fn Duel::break_poise(self : Duel, n : Int32, sound : (String) -> Unit) -> Unit {
  self.stagger += n
  self.poise_timer = 165
  if self.stagger >= 100 {
    self.stagger = 0
    self.warden.begin(Stagger)
    sound("break")
  }
}

///|
fn Duel::strike(self : Duel, sound : (String) -> Unit) -> Unit {
  let p = self.hero
  let b = self.warden
  if !p.in_range(b) {
    return
  }
  let strong = p.motion == Heavy || p.motion == Flare || p.motion == Cut(3)
  let exposed = b.motion == Stagger
  let damage = timing(p.motion).damage
  b.hp = (b.hp - (if exposed { damage * 2 } else { damage })).max(0)
  b.flash = 7
  self.impact(
    b,
    if p.motion == Flare {
      0x88faff
    } else {
      0xffbd51
    },
    match p.motion {
      Heavy => 8
      Flare | Cut(3) => 6
      _ => 3
    },
  )
  sound(if strong { "heavy" } else { "hit" })
  if b.hp == 0 {
    b.begin(Fallen)
    self.locked = false
    sound("win")
  } else if !exposed {
    self.break_poise(if strong { 44 } else { 17 }, sound)
  }
}

///|
fn Duel::receive(self : Duel, sound : (String) -> Unit) -> Unit {
  let p = self.hero
  let b = self.warden
  if !b.in_range(p) {
    return
  }
  if (p.motion == Roll && p.tick >= 2 && p.tick <= 18) ||
    (p.lift() > 0.84 && b.motion == Sweep) {
    sound("evade")
    return
  }
  let damage = timing(b.motion).damage
  if p.motion == Guarding &&
    facing(p.yaw).dot(b.pos.sub(p.pos).normalize()) > 0.15 {
    if self.guard_age <= 9 {
      self.focus = (self.focus + 25).min(100)
      self.impact(p, 0x98faff, 6)
      sound("parry")
      self.break_poise(65, sound)
      return
    }
    let held = self.stamina >= damage.to_double()
    self.spend(damage.to_double())
    if held {
      self.impact(p, 0xffd286, 3)
      sound("block")
      p.pos = p.pos.add(facing(b.yaw).scale(0.27))
      return
    }
  }
  p.hp = (p.hp - damage).max(0)
  p.flash = 14
  p.begin(if p.hp == 0 { Fallen } else { Stagger })
  p.pos = p.pos.add(facing(b.yaw).scale(0.42))
  self.impact(p, 0xff5625, 5)
  sound(if p.hp == 0 { "lose" } else { "hurt" })
}

///|
fn Duel::start_move(
  self : Duel,
  m : Move,
  dir : @math3d.Vec3,
  sound : (String) -> Unit,
) -> Unit {
  let p = self.hero
  let cost = timing(m).cost
  if cost > self.stamina ||
    (m == Flare && self.focus < 25) ||
    (m == Drink && (self.flasks == 0 || p.hp == Vitality)) {
    return
  }
  if cost > 0 {
    self.spend(cost)
  }
  if m == Flare {
    self.focus -= 25
  }
  self.combo = match m {
    Cut(n) => n
    _ => 0
  }
  self.chain = timing(m).frames.end + 18
  self.travel = dir
  if m == Heavy {
    sound("draw")
  }
  if m == Roll {
    if dir.length() < 0.1 {
      self.travel = facing(p.yaw).negate()
    }
    p.yaw = heading(self.travel)
    sound("roll")
  } else if self.locked {
    p.yaw = heading(self.warden.pos.sub(p.pos))
  } else if dir.length() > 0.1 {
    p.yaw = heading(dir)
  }
  p.begin(m)
}

///|
fn Duel::control(self : Duel, input : Input, sound : (String) -> Unit) -> Unit {
  let p = self.hero
  let dir = facing(self.yaw)
    .scale(input.forward)
    .add(facing(self.yaw + @math.PI * 0.5).scale(input.right))
  let dir = if dir.length() > 1 { dir.normalize() } else { dir }
  let free = p.motion == Ready || p.motion == Guarding
  let cancel = timing(p.motion).frames.can_cancel(p.tick)
  if self.buffer.pending is Some(request) &&
    (free || (cancel && (request == Roll || request == Cut(1)))) {
    let m = if request == Cut(1) && self.chain > 0 {
      Cut(self.combo % 3 + 1)
    } else {
      request
    }
    self.start_move(m, dir, sound)
    ignore(self.buffer.take())
  }
  if p.motion == Ready || p.motion == Guarding {
    if input.block {
      if p.motion != Guarding {
        p.begin(Guarding)
        self.guard_age = if self.guard_rest == 0 { 0 } else { 10 }
        self.guard_rest = 27
      }
      self.guard_age += 1
    } else if p.motion == Guarding {
      p.begin(Ready)
    }
    let sprint = self.held > 12 &&
      !input.block &&
      self.stamina >= 1 &&
      dir.length() > 0.1
    let speed = if input.block { 2.35 } else if sprint { 7.4 } else { 4.3 }
    if sprint {
      self.spend(0.29)
    }
    p.walk(dir.scale(speed / 60))
    if self.locked {
      p.yaw = heading(self.warden.pos.sub(p.pos))
    } else if dir.length() > 0.1 {
      p.yaw += wrap(heading(dir) - p.yaw) * 0.38
    }
  } else if p.motion == Roll {
    let phase = p.tick.to_double() / 32
    p.pos = p.pos.add(self.travel.scale(0.17 * (1 - phase * 0.82)))
  } else if p.motion == Jump {
    p.pos = p.pos.add(self.travel.scale(0.092))
  } else if p.motion == Drink && timing(Drink).frames.phase(p.tick) == Active {
    self.flasks -= 1
    p.hp = (p.hp + 64).min(Vitality)
    self.burst = Some({
      origin: p.pos.add(v(0, 1, 0)),
      color: 0xffdc66,
      force: 0,
      cause: Drink,
      age: 0,
    })
    sound("heal")
  } else if timing(p.motion).damage > 0 {
    let frames = timing(p.motion).frames
    let until_hit = frames.contact - p.tick
    if until_hit == 6 {
      sound(
        match p.motion {
          Flare => "flare"
          Heavy => "heave"
          Cut(2) => "return"
          Cut(3) => "finish"
          _ => "swing"
        },
      )
    }
    if until_hit >= 0 && until_hit < 8 {
      let steps = advance_at(until_hit.to_double()) -
        advance_at(until_hit.to_double() + 1)
      p.pos = p.pos.add(facing(p.yaw).scale(steps))
    }
    if frames.phase(p.tick) == Active {
      self.strike(sound)
    }
  }
}

///|
fn Duel::boss(self : Duel, sound : (String) -> Unit) -> Unit {
  let b = self.warden
  let delta = self.hero.pos.sub(b.pos)
  let distance = delta.length()
  if !self.awake {
    if distance > 8.6 {
      return
    }
    self.awake = true
    sound("bell")
  }
  let enraged = b.hp <= BossHp / 2
  if b.motion == Ready {
    b.yaw = heading(delta)
    let next = match self.pattern % 4 {
      0 => Sweep
      1 => Crush
      2 => if enraged { Lunge } else { Sweep }
      _ => Lunge
    }
    if distance <= (if next == Lunge { 4.7 } else { 2.85 }) {
      self.pattern += 1
      b.begin(next)
      sound("windup")
    } else {
      b.walk(delta.normalize().scale(if enraged { 0.059 } else { 0.041 }))
    }
  } else if b.motion != Stagger {
    let frames = timing(b.motion).frames
    let left = frames.contact - b.tick
    if left >= 16 {
      b.yaw = heading(delta)
    }
    if left == 12 {
      sound("tell")
    }
    if left == 6 {
      sound(if b.motion == Crush { "heave" } else { "swing" })
    }
    if left >= 0 && left < 10 {
      let step = if b.motion == Lunge { 0.218 } else { 0.047 }
      b.pos = b.pos.add(facing(b.yaw).scale(step))
    }
    if frames.phase(b.tick) == Active {
      if b.motion == Crush {
        sound("slam")
      }
      self.receive(sound)
    }
  }
}

///|
/// Separate the two capsules while respecting the circular parapet.
fn Duel::separate(self : Duel) -> Unit {
  let p = self.hero
  let b = self.warden
  b.pos = bounded(b.pos)
  p.pos = bounded(p.pos)
  let d = p.pos.sub(b.pos)
  if d.length() < 1.42 {
    let n = if d.length() < 0.001 { facing(b.yaw) } else { d.normalize() }
    p.pos = bounded(b.pos.add(n.scale(1.42)))
    b.pos = bounded(p.pos.sub(n.scale(1.42)))
  }
}

///|
/// Forward travel in metres, shared with sub-frame sampling of the sword path.
pub fn advance_at(before_contact : Double) -> Double {
  let t = (1.0 - before_contact / 8).clamp(min=0, max=1)
  0.52 * t * t * (3 - 2 * t)
}

///|
pub fn Duel::step(self : Duel, input : Input, sound : (String) -> Unit) -> Unit {
  if self.burst is Some(burst) {
    burst.age += 1
    if burst.age > 28 {
      self.burst = None
    }
  }
  if self.finished() {
    if self.freeze.consume_tick() {
      return
    }
    for f in [self.hero, self.warden] {
      f.tick += 1
      f.flash = (f.flash - 1).max(0)
      f.speed *= 0.78
      if f.hp > 0 && f.motion != Ready && f.tick >= timing(f.motion).frames.end {
        f.begin(Ready)
      }
    }
    return
  }
  if input.lock {
    self.locked = !self.locked
  }
  if input.evade {
    self.held += 1
  } else {
    if self.held > 0 && self.held <= 12 {
      self.buffer.offer(Roll, ticks=13)
    }
    self.held = 0
  }
  if input.action is Some(action) {
    self.buffer.offer(
      match action {
        Attack => Cut(1)
        PowerAttack => Heavy
        Cast => Flare
        Leap => Jump
        Heal => Drink
      },
      ticks=13,
    )
  }
  if self.freeze.consume_tick() {
    return
  }
  self.ticks += 1
  self.guard_rest = (self.guard_rest - 1).max(0)
  self.chain = (self.chain - 1).max(0)
  self.poise_timer = (self.poise_timer - 1).max(0)
  if self.poise_timer == 0 {
    self.stagger = (self.stagger - 1).max(0)
  }
  for f in [self.hero, self.warden] {
    f.tick += 1
    f.flash = (f.flash - 1).max(0)
    f.speed *= 0.75
    let duration = if f.motion == Stagger && physical_equal(f, self.warden) {
      90
    } else {
      timing(f.motion).frames.end
    }
    if duration > 0 && f.tick >= duration {
      f.begin(Ready)
    }
  }
  self.tracking += ((if self.locked { 1.0 } else { 0.0 }) - self.tracking) * 0.1
  if self.locked {
    let goal = heading(self.warden.pos.sub(self.hero.pos))
    self.yaw = wrap(self.yaw + wrap(goal - self.yaw) * 0.23)
    self.pitch += (0.397 - self.pitch) * 0.095
  } else {
    self.yaw = wrap(self.yaw + input.yaw)
    self.pitch = (self.pitch + input.pitch).clamp(min=-0.12, max=0.98)
  }
  self.control(input, sound)
  if !self.finished() {
    self.boss(sound)
  }
  self.separate()
  self.buffer.advance()
  if self.regen > 0 {
    self.regen -= 1
  } else if self.hero.motion == Ready || self.hero.motion == Guarding {
    self.stamina = (self.stamina + (if input.block { 0.19 } else { 0.63 })).min(
      100.0,
    )
  }
}
