///|
#derive(Eq, Debug)
pub(all) enum Side {
  Ours
  Theirs
}

///|
pub fn Side::other(self : Side) -> Side {
  match self {
    Ours => Theirs
    Theirs => Ours
  }
}

///|
pub struct Fighter {
  /// Index in `Battle::fighters`.
  id : Int32
  side : Side
  kind : Kind
  stars : Int32
  max_hp : Int32
  mut hp : Int32
  attack : Int32
  armor : Int32
  /// The cell it stands on, or is walking to.
  mut cell : Int32
  /// The cell it left, for drawing the walk.
  mut from : Int32
  mut walking : Int32
  mut walk_ticks : Int32
  mut leaping : Bool
  mut wait : Int32
  mut target : Int32
  /// Ticks of preparation left, and the cell it will land on.
  mut charging : Int32
  mut aim : Int32
  mut stunned : Int32
  mut guarded : Int32
  /// Ticks of the last blow given and taken, for drawing.
  mut swung_at : Int32
  mut hurt_at : Int32
  mut dealt : Int32
  mut taken : Int32
  mut healed : Int32
  /// -1 while alive.
  mut fell_at : Int32
  mut slain_by : Kind?
}

///|
/// A fighter on its post. Hit points and attack grow by `hp` and `attack`
/// percent, armor by `armor` points.
fn Fighter::new(
  id : Int32,
  side : Side,
  post : Post,
  hp~ : Int32,
  attack~ : Int32,
  armor~ : Int32,
) -> Fighter {
  let max_hp = post.kind.hp(post.stars) * (100 + hp) / 100
  let cell = grid.cell(post.column, post.row)
  {
    id,
    side,
    kind: post.kind,
    stars: post.stars,
    max_hp,
    hp: max_hp,
    attack: post.kind.attack(post.stars) * (100 + attack) / 100,
    armor: post.kind.stats().armor + armor,
    cell,
    from: cell,
    walking: 0,
    walk_ticks: 1,
    leaping: false,
    wait: 20,
    target: -1,
    charging: 0,
    aim: 0,
    stunned: 0,
    guarded: 0,
    swung_at: -100,
    hurt_at: -100,
    dealt: 0,
    taken: 0,
    healed: 0,
    fell_at: -1,
    slain_by: None,
  }
}

///|
pub fn Fighter::alive(self : Fighter) -> Bool {
  self.hp > 0
}

///|
/// Its middle as drawn, in cells, between the two ends of a step.
pub fn Fighter::position(self : Fighter) -> (Double, Double) {
  let left = self.walking.to_double() / self.walk_ticks.to_double()
  let ((x, y), (from_x, from_y)) = (
    grid.place(self.cell),
    grid.place(self.from),
  )
  (
    x.to_double() + (from_x - x).to_double() * left + 0.5,
    y.to_double() + (from_y - y).to_double() * left + 0.5,
  )
}

///|
fn Fighter::walk_to(self : Fighter, cell : Int32, ticks : Int32) -> Unit {
  self.from = self.cell
  self.cell = cell
  self.walking = ticks
  self.walk_ticks = ticks
}

///|
/// Held still for a while, and out of whatever it was preparing.
fn Fighter::stun(self : Fighter, ticks : Int32) -> Unit {
  self.stunned = self.stunned.max(ticks)
  if self.charging > 0 {
    self.charging = 0
    self.wait = self.kind.stats().period / 2
  }
}

///|
/// A blow on its way. Damage lands with the picture, not when it is loosed.
pub struct Flight {
  kind : Kind
  source : Int32
  side : Side
  target : Int32
  from : (Double, Double)
  cell : Int32
  born : Int32
  lands : Int32
}

///|
/// The commander's one order per battle.
#derive(Eq, Debug)
pub(all) enum Order {
  /// Hurts and stuns every enemy in 3x3 cells; a stun breaks preparation.
  Bolt
  /// Heals every ally in 3x3 cells and halves what they take for a while.
  Ward
}
