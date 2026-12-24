///|
/// Every tool. Names, pictures and explanations belong to the view.
#derive(Eq, Debug)
pub(all) enum Kind {
  Dagger
  Sword
  Spear
  Axe
  Buckler
  Tower
  Apple
  Whetstone
  Plate
  Hourglass
  Vial
  Flag
  Spikes
  Mail
  Charm
  // Carried by rivals only: slow, heavy, and stoppable by bracing.
  Hammer
  Cauldron
  Chain
}

///|
#derive(Eq, Debug)
pub(all) enum Class {
  Weapon
  Guard
  Food
  /// Does nothing alone; changes its neighbors.
  Helper
  /// Works by being in the pack.
  Worn
}

///|
pub(all) struct Spec {
  class : Class
  /// Cells at turn 0, from the top left.
  shape : Array[(Int32, Int32)]
  price : Int32
  /// Ticks of 1/60 s between uses; 0 when it is never used.
  period : Int32
  /// The one number it has, at 1, 2 and 3 stars.
  value : Array[Int32]
  /// First match whose shop may sell it; 0 for rivals' tools.
  since : Int32
}

///|
pub let max_level : Int32 = 3

///|
pub fn Kind::spec(self : Kind) -> Spec {
  let one = [(0, 0)]
  let tall = [(0, 0), (0, 1)]
  let square = [(0, 0), (1, 0), (0, 1), (1, 1)]
  fn tool(
    class : Class,
    shape : Array[(Int32, Int32)],
    price : Int32,
    period : Int32,
    value : Array[Int32],
    since : Int32,
  ) -> Spec {
    { class, shape, price, period, value, since, }
  }

  match self {
    Dagger => tool(Weapon, one, 3, 60, [3, 5, 8], 1)
    Sword => tool(Weapon, tall, 4, 100, [9, 16, 24], 1)
    Spear => tool(Weapon, [(0, 0), (0, 1), (0, 2)], 5, 120, [12, 21, 31], 5)
    Axe => tool(Weapon, [(0, 0), (1, 0), (0, 1)], 6, 180, [28, 50, 74], 4)
    Buckler => tool(Guard, one, 3, 120, [7, 12, 18], 1)
    Tower => tool(Guard, tall, 5, 180, [22, 38, 56], 7)
    Apple => tool(Food, one, 2, 150, [5, 9, 13], 2)
    Whetstone => tool(Helper, one, 2, 0, [2, 4, 6], 1)
    Plate => tool(Helper, one, 2, 0, [4, 7, 10], 3)
    Hourglass => tool(Helper, one, 4, 0, [30, 50, 70], 4)
    Vial => tool(Helper, one, 4, 0, [1, 2, 3], 6)
    Flag => tool(Helper, tall, 5, 0, [3, 5, 8], 6)
    Spikes => tool(Helper, one, 4, 0, [6, 11, 16], 7)
    Mail => tool(Worn, tall, 5, 0, [1, 2, 3], 5)
    Charm => tool(Worn, one, 4, 0, [1, 2, 3], 8)
    Hammer => tool(Weapon, square, 0, 310, [26, 56, 90], 0)
    Cauldron => tool(Weapon, square, 0, 330, [7, 15, 22], 0)
    Chain => tool(Weapon, [(0, 0), (0, 1), (0, 2)], 0, 300, [80, 110, 140], 0)
  }
}

///|
/// Tools the shop can sell, in the order they appear.
pub let goods : Array[Kind] = [
  Dagger,
  Sword,
  Buckler,
  Whetstone,
  Apple,
  Plate,
  Hourglass,
  Axe,
  Spear,
  Mail,
  Vial,
  Flag,
  Spikes,
  Tower,
  Charm,
]

///|
/// The big attacks a brace is for.
pub fn Kind::mighty(self : Kind) -> Bool {
  self is (Hammer | Cauldron | Chain)
}

///|
/// What a helper does to a neighbor.
#derive(Eq, Debug)
pub(all) enum Effect {
  Damage
  Shield
  Speed
  Venom
  Thorn
}

///|
/// The effect `self` has on a neighbor of `other`'s kind, if any.
pub fn Kind::helps(self : Kind, other : Kind) -> Effect? {
  let class = other.spec().class
  match self {
    Whetstone | Flag if class == Weapon && !other.mighty() => Some(Damage)
    Vial if class == Weapon && !other.mighty() => Some(Venom)
    Plate if class == Guard => Some(Shield)
    Spikes if class == Guard => Some(Thorn)
    Hourglass if other.spec().period > 0 => Some(Speed)
    _ => None
  }
}

///|
/// Cells of a tool after `turn` quarter turns, moved back to the top left. The
/// order of cells is kept, so a grip on cell `n` survives turning.
pub fn Kind::cells(self : Kind, turn : Int32) -> Array[(Int32, Int32)] {
  let mut cells = self.spec().shape
  for _ in 0..<(turn % 4) {
    cells = cells.map(cell => (0 - cell.1, cell.0))
  }
  let left = cells.fold(init=0, (least, cell) => least.min(cell.0))
  let top = cells.fold(init=0, (least, cell) => least.min(cell.1))
  cells.map(cell => (cell.0 - left, cell.1 - top))
}

///|
/// Turns that look different: 1 for a square, 2 for a bar, 4 for a corner.
pub fn Kind::turns(self : Kind) -> Int32 {
  let shape = self.spec().shape
  if shape.length() == 1 || shape.length() == 4 {
    1
  } else if shape.iter().all(cell => cell.0 == 0) {
    2
  } else {
    4
  }
}

///|
/// Stable name for snapshots.
pub fn Kind::id(self : Kind) -> String {
  match self {
    Dagger => "dagger"
    Sword => "sword"
    Spear => "spear"
    Axe => "axe"
    Buckler => "buckler"
    Tower => "tower"
    Apple => "apple"
    Whetstone => "whetstone"
    Plate => "plate"
    Hourglass => "hourglass"
    Vial => "vial"
    Flag => "flag"
    Spikes => "spikes"
    Mail => "mail"
    Charm => "charm"
    Hammer => "hammer"
    Cauldron => "cauldron"
    Chain => "chain"
  }
}
