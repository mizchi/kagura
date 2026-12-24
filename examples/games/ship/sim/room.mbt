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
fn Room::wreck(self : Room, pips : Int32) -> Unit {
  self.damage = (self.damage + pips).min(self.level)
  self.mended = 0.0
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
