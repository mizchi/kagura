///|
let strike_frames : @action_timing.Timing = @action_timing.Timing::new(
  contact=4,
  active=4,
  end=19,
  cancel_from=10,
)

///|
let breaker_frames : @action_timing.Timing = @action_timing.Timing::new(
  contact=13,
  active=4,
  end=36,
  cancel_from=20,
)

///|
fn Game::follow_camera(self : Game) -> Unit {
  let target = clamp(self.player.x - 320.0, 0.0, 2280.0 - 960.0 + 100.0)
  self.camera += (target - self.camera) * 0.12
}

///|
pub fn Game::step(self : Game, input : Input) -> Unit {
  let pause = input.pause && !self.previous_pause
  let evade = input.evade && !self.previous_evade
  let retry = input.retry && !self.previous_retry
  let start = input.start && !self.previous_start
  let strike = input.strike && !self.previous_strike
  self.previous_pause = input.pause
  self.previous_evade = input.evade
  self.previous_retry = input.retry
  self.previous_start = input.start
  self.previous_strike = input.strike
  if self.mode.current() == Title {
    if input.start || input.strike || input.breaker || input.evade {
      self.start()
    } else {
      return
    }
  } else if (self.mode.current() == Lost || self.mode.current() == Cleared) &&
    (start || retry || strike) {
    self.start()
    return
  }
  if retry {
    self.start()
    return
  }
  if self.mode.current() == Paused && start {
    self.mode.show(Playing)
  }
  if pause {
    match self.mode.current() {
      Paused => self.mode.show(Playing)
      Playing => self.mode.show(Paused)
      _ => ()
    }
  }
  if self.mode.current() != Playing {
    return
  }
  self.frames += 1
  let p = self.player
  let amount = (input.x * input.x + input.z * input.z).sqrt().max(1.0)
  let x = clamp(input.x / amount, -1.0, 1.0)
  let z = clamp(input.z / amount, -1.0, 1.0)
  if evade {
    p.evade_buffer.offer((), ticks=12)
    p.evade_x = if x.abs() + z.abs() < 0.1 { -p.facing } else { x }
    p.evade_z = z
  }
  if input.strike || input.breaker {
    p.attack.offer(input.breaker, ticks=7)
  }
  for b in self.bursts {
    b.age += 1
  }
  for i = self.bursts.length() - 1; i >= 0; i = i - 1 {
    if self.bursts[i].age > 20 {
      ignore(self.bursts.remove(i))
    }
  }
  if self.shake > 0 {
    self.shake -= 1
  }
  if self.hit_stop.consume_tick() {
    return
  }
  self.tick += 1
  if self.announce > 0 {
    self.announce -= 1
  }
  if p.invulnerable > 0 {
    p.invulnerable -= 1
  }
  if p.evade_cooldown > 0 {
    p.evade_cooldown -= 1
  }
  if p.combo_timer > 0 {
    p.combo_timer -= 1
  }
  if self.chain_timer > 0 {
    self.chain_timer -= 1
  } else {
    self.chain = 0
  }
  if p.evade_buffer.pending is Some(_) &&
    p.evade_cooldown == 0 &&
    (
      p.action == "idle" ||
      (p.action == "strike" && strike_frames.can_cancel(p.age)) ||
      (p.action == "breaker" && breaker_frames.can_cancel(p.age))
    ) {
    p.action = "evade"
    p.age = 0
    p.evade_cooldown = 58
    ignore(p.evade_buffer.take())
    p.invulnerable = 14
    self.dodges += 1
    self.effect(p.x, p.z, "evade")
  }
  if p.action == "idle" {
    if x.abs() > 0.1 {
      p.facing = if x < 0.0 { -1.0 } else { 1.0 }
    }
    p.x += x * 3.4
    p.z += z * 2.3
    if p.attack.pending is Some(heavy) {
      self.begin_attack(heavy)
    }
  } else {
    p.age += 1
    if p.action == "strike" {
      if strike_frames.phase(p.age) == Active {
        self.resolve_strike()
      }
      if p.age <= 6 {
        p.x += p.facing * 1.5
      }
      if p.age >= strike_frames.end {
        p.action = "idle"
      }
    } else if p.action == "breaker" {
      if breaker_frames.phase(p.age) == Active {
        self.resolve_strike()
      }
      if p.age >= 10 && p.age <= 15 {
        p.x += p.facing * 2.4
      }
      if p.age >= breaker_frames.end {
        p.action = "idle"
      }
    } else if p.action == "evade" {
      p.x += p.evade_x * (if p.age < 12 { 6.5 } else { 2.2 })
      p.z += p.evade_z * (if p.age < 12 { 5.2 } else { 1.6 })
      if p.age >= 18 {
        p.action = "idle"
      }
    } else if p.action == "hurt" && p.age >= 22 {
      p.action = "idle"
    }
  }
  p.attack.advance()
  p.evade_buffer.advance()
  p.x = clamp(
    p.x,
    self.stage.to_double() * 760.0 + 20.0,
    self.gate_x() - (if self.remaining() > 0 { 20.0 } else { 0.0 }),
  )
  p.z = clamp(p.z, 300.0, 445.0)
  self.update_enemies()
  if self.mode.current() != Playing {
    return
  }
  if self.remaining() == 0 {
    if self.stage == 2 {
      self.mode.show(Cleared)
      self.effect(p.x, p.z - 55.0, "clear")
    } else if p.x >= self.gate_x() - 45.0 {
      self.stage += 1
      self.announce = 110
      p.x = self.stage.to_double() * 760.0 + 40.0
      self.spawn_stage()
      self.effect(p.x, p.z, "gate")
    }
  }
  self.follow_camera()
}
