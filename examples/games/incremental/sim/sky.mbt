///|
/// The sky the net works in, in pixels of the scene.
pub let sky_width : Double = 616.0

///|
pub let sky_height : Double = 336.0

///|
#derive(Eq, Debug)
pub(all) enum StarKind {
  White
  Blue
  Meteor
}

///|
/// White stars one star counts as.
pub fn StarKind::worth(self : StarKind) -> Double {
  match self {
    White => 1.0
    Blue => 3.0
    Meteor => 0.0
  }
}

///|
pub struct Star {
  kind : StarKind
  mut x : Double
  mut y : Double
  /// Pixels per second.
  vx : Double
  vy : Double
}

///|
/// Stars a second before flutes.
let base_supply : Double = 2.6

///|
fn World::supply(self : World) -> Double {
  base_supply * @math.pow(1.2, self.count(Flute).to_double())
}

///|
/// A loose bunch enters from the top or the left and drifts down to the right.
fn World::spawn_bunch(self : World) -> Int32 {
  let rng = self.rng
  let size = 2 + rng.below(4)
  let (x, y) = if rng.below(4) == 0 {
    (-30.0, rng.between(0.0, sky_height * 0.5))
  } else {
    (rng.between(0.0, sky_width * 0.86), -30.0)
  }
  let (vx, vy) = (rng.between(14.0, 48.0), rng.between(34.0, 62.0))
  for _ in 0..<size {
    self.stars.push({
      kind: if rng.below(100) < self.count(Flute) * 5 {
        Blue
      } else {
        White
      },
      x: x + rng.between(-44.0, 44.0),
      y: y + rng.between(-44.0, 24.0),
      vx: vx + rng.between(-4.0, 4.0),
      vy: vy + rng.between(-4.0, 4.0),
    })
  }
  size
}

///|
fn World::spawn_meteor(self : World) -> Unit {
  self.stars.push({
    kind: Meteor,
    x: -20.0,
    y: self.rng.between(20.0, sky_height * 0.55),
    vx: 230.0,
    vy: self.rng.between(10.0, 50.0),
  })
  self.events.push(MeteorCame)
}

///|
fn World::step_sky(self : World) -> Unit {
  self.until_bunch -= 1.0 / 60.0
  if self.until_bunch <= 0.0 {
    let size = self.spawn_bunch()
    self.until_bunch += size.to_double() / self.supply()
  }
  if self.lens == Some(Meteors) {
    self.until_meteor -= 1
    if self.until_meteor <= 0 {
      self.spawn_meteor()
      self.until_meteor = meteor_gap * 60
    }
  }
  for star in self.stars {
    star.x += star.vx / 60.0
    star.y += star.vy / 60.0
  }
  self.stars.retain(star => star.y < sky_height && star.x < sky_width + 20.0)
}

///|
pub fn World::net_radius(self : World) -> Double {
  44.0 + 6.0 * self.count(Net).to_double()
}

///|
/// Ticks the net needs to be wound back in.
pub fn World::net_ticks(self : World) -> Int32 {
  if self.style == Some(Hands) {
    18
  } else {
    30
  }
}

///|
/// Stardust for one white star, before the size of the catch counts.
pub fn World::star_value(self : World) -> Double {
  let craft = if self.style == Some(Hands) { hands_bonus } else { 1.0 }
  @math.pow(cloth_bonus, self.count(Cloth).to_double()) *
  craft *
  self.blessing()
}

///|
/// A bigger catch pays more for every star in it.
pub fn bunch_bonus(count : Int32) -> Double {
  1.0 + 0.2 * (count - 1).max(0).to_double()
}

///|
pub fn chain_bonus(chain : Int32) -> Double {
  1.0 + 0.1 * chain.to_double()
}

///|
/// Stars in one throw needed to lengthen the chain.
pub let chain_catch : Int32 = 3

///|
pub let chain_limit : Int32 = 10

///|
/// What throwing the net at a point would bring in right now.
pub struct Catch {
  count : Int32
  /// Stardust in all, meteors included.
  gain : Double
  meteors : Int32
}

///|
pub fn World::preview(self : World, x : Double, y : Double) -> Catch {
  let reach = self.net_radius()
  let mut count = 0
  let mut meteors = 0
  let mut worth = 0.0
  for star in self.stars {
    if caught(star, x, y, reach) {
      count += 1
      worth += star.kind.worth()
      if star.kind == Meteor {
        meteors += 1
      }
    }
  }
  let gain = worth *
    self.star_value() *
    bunch_bonus(count) *
    chain_bonus(self.chain) +
    self.meteor_value() * meteors.to_double()
  { count, gain, meteors, }
}

///|
fn caught(star : Star, x : Double, y : Double, reach : Double) -> Bool {
  let (dx, dy) = (star.x - x, star.y - y)
  dx * dx + dy * dy <= reach * reach
}

///|
/// Throw the net. False while it is still being wound back.
pub fn World::throw_net(self : World, x : Double, y : Double) -> Bool {
  if self.winding > 0 || self.done() {
    return false
  }
  let found = self.preview(x, y)
  self.winding = self.net_ticks()
  self.throws += 1
  if found.count == 0 {
    self.misses += 1
    self.events.push(Missed(x, y, self.chain))
    self.chain = 0
    return true
  }
  let reach = self.net_radius()
  self.caught += found.count
  self.stars.retain(star => !caught(star, x, y, reach))
  // Meteors are worth seconds of income, so they must not raise it themselves.
  let from_stars = found.gain - self.meteor_value() * found.meteors.to_double()
  self.gather(found.gain)
  self.netted += found.gain
  self.hand_rate += from_stars / hand_memory
  if found.count >= chain_catch {
    self.chain = (self.chain + 1).min(chain_limit)
    if self.style == Some(Gears) {
      self.rush = rush_ticks
    }
  }
  self.events.push(Caught(x, y, found))
  true
}
