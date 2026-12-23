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
  mut column : Int32
  mut row : Int32
  /// The cell it left, for drawing the walk.
  mut from_column : Int32
  mut from_row : Int32
  mut walking : Int32
  mut walk_ticks : Int32
  mut leaping : Bool
  mut wait : Int32
  mut target : Int32
  /// Ticks of preparation left, and the cell it will land on.
  mut charging : Int32
  mut aim_column : Int32
  mut aim_row : Int32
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
pub fn Fighter::alive(self : Fighter) -> Bool {
  self.hp > 0
}

///|
/// Where a fighter is drawn, in cells, between the two ends of a step.
pub fn Fighter::position(self : Fighter) -> (Double, Double) {
  let left = self.walking.to_double() / self.walk_ticks.to_double()
  (
    self.column.to_double() +
    (self.from_column - self.column).to_double() * left,
    self.row.to_double() + (self.from_row - self.row).to_double() * left,
  )
}

///|
/// A blow on its way. Damage lands with the picture, not when it is loosed.
pub struct Flight {
  kind : Kind
  source : Int32
  side : Side
  target : Int32
  from : (Double, Double)
  column : Int32
  row : Int32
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
