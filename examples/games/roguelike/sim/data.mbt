///|
#derive(Eq, Hash, Debug)
pub(all) enum MonsterKind {
  Rat
  Bat
  Goblin
  Hound
  Archer
  Ogre
  Spider
  Skeleton
  Guardian
}

///|
pub let monster_kinds : Array[MonsterKind] = [
  Rat,
  Bat,
  Goblin,
  Hound,
  Archer,
  Ogre,
  Spider,
  Skeleton,
  Guardian,
]

///|
pub(all) struct MonsterStats {
  hp : Int32
  /// Damage of one hit, before armor.
  low : Int32
  high : Int32
  armor : Int32
  /// Time to walk one cell. A player's turn is 10, and so is every attack.
  pace : Int32
  xp : Int32
}

///|
pub fn MonsterKind::stats(self : MonsterKind) -> MonsterStats {
  match self {
    Rat => { hp: 6, low: 1, high: 3, armor: 0, pace: 10, xp: 2, }
    Bat => { hp: 5, low: 1, high: 3, armor: 0, pace: 5, xp: 2, }
    Goblin => { hp: 10, low: 2, high: 5, armor: 0, pace: 10, xp: 4, }
    Hound => { hp: 12, low: 4, high: 7, armor: 0, pace: 5, xp: 6, }
    Archer => { hp: 12, low: 6, high: 9, armor: 0, pace: 10, xp: 7, }
    Ogre => { hp: 34, low: 12, high: 18, armor: 0, pace: 10, xp: 14, }
    Spider => { hp: 18, low: 4, high: 6, armor: 0, pace: 10, xp: 9, }
    Skeleton => { hp: 26, low: 8, high: 12, armor: 3, pace: 20, xp: 14, }
    Guardian => { hp: 66, low: 15, high: 21, armor: 1, pace: 10, xp: 40, }
  }
}

///|
/// Swings only after a turn of raising its weapon, and hits everyone beside it.
pub fn MonsterKind::is_brute(self : MonsterKind) -> Bool {
  self is (Ogre | Guardian)
}

///|
/// What one unknown potion or scroll turns out to do.
#derive(Eq, Hash, Debug)
pub(all) enum Effect {
  Heal
  Haste
  Might
  Sleep
  Poison
  Teleport
  Fear
  Fire
  Map
  Alarm
}

///|
pub let effects : Array[Effect] = [
  Heal,
  Haste,
  Might,
  Sleep,
  Poison,
  Teleport,
  Fear,
  Fire,
  Map,
  Alarm,
]

///|
pub fn Effect::is_potion(self : Effect) -> Bool {
  self is (Heal | Haste | Might | Sleep | Poison)
}

///|
/// Gets the player out of a fight, whatever the enemy is.
pub fn Effect::is_escape(self : Effect) -> Bool {
  self is (Teleport | Fear)
}

///|
/// How often each effect lies on a floor, relative to its own kind.
fn Effect::weight(self : Effect) -> Int32 {
  match self {
    Heal => 34
    Haste => 15
    Might => 15
    Sleep => 18
    Poison => 18
    Teleport => 26
    Fear => 18
    Fire => 22
    Map => 16
    Alarm => 18
  }
}

///|
#derive(Eq, Debug)
pub(all) enum WeaponKind {
  Dagger
  Sword
  /// Hits everyone beside the player.
  Axe
  /// Reaches two cells in a straight line.
  Spear
}

///|
#derive(Eq, Debug)
pub(all) struct Weapon {
  kind : WeaponKind
  plus : Int32
}

///|
/// Damage of one hit, before strength and armor.
pub fn Weapon::damage(self : Weapon) -> (Int32, Int32) {
  let (low, high) = match self.kind {
    Dagger => (3, 5)
    Sword => (5, 8)
    Axe => (4, 6)
    Spear => (4, 6)
  }
  (low + self.plus, high + self.plus)
}

///|
#derive(Eq, Debug)
pub(all) enum Item {
  Dose(Effect)
  Arm(Weapon)
  /// One less damage from every hit.
  Plate
}

///|
/// Offered at every new level.
#derive(Eq, Debug)
pub(all) enum Perk {
  Vigor
  Strength
  Breath
}

///|
pub let vigor_gain : Int32 = 8

///|
/// Experience needed to leave each level.
pub fn level_cost(level : Int32) -> Int32 {
  8 + level * 7
}

///|
/// One group of monsters, placed together.
priv struct Band {
  kinds : Array[MonsterKind]
}

///|
fn band(kinds : Array[MonsterKind]) -> Band {
  { kinds, }
}

///|
pub let depth_count : Int32 = 5

///|
/// Each floor shows one or two new enemies and repeats the ones before it. The
/// set is fixed and only the rooms are random, so no seed is a gift or a trap.
fn bands(depth : Int32) -> Array[Band] {
  match depth {
    1 =>
      [
        band([Rat]),
        band([Rat, Rat]),
        band([Bat]),
        band([Goblin]),
        band([Rat, Rat]),
      ]
    2 =>
      [
        band([Goblin, Goblin]),
        band([Goblin, Goblin, Goblin]),
        band([Hound]),
        band([Bat, Bat]),
        band([Rat, Rat, Rat]),
        band([Goblin, Goblin]),
      ]
    3 =>
      [
        band([Archer]),
        band([Hound, Hound]),
        band([Goblin, Goblin, Goblin, Archer]),
        band([Ogre]),
        band([Spider, Spider]),
        band([Bat, Bat, Bat]),
      ]
    4 =>
      [
        band([Skeleton]),
        band([Spider, Spider, Spider]),
        band([Ogre, Goblin, Goblin]),
        band([Archer, Archer]),
        band([Hound, Hound, Hound]),
        band([Goblin, Goblin, Goblin, Goblin]),
      ]
    _ =>
      [
        band([Skeleton, Archer]),
        band([Ogre, Spider]),
        band([Spider, Spider, Spider]),
        band([Hound, Hound, Hound]),
        band([Archer, Archer, Goblin, Goblin]),
        band([Ogre]),
      ]
  }
}

///|
/// Who sleeps in the closed room of each floor.
fn vault_band(depth : Int32) -> Array[MonsterKind] {
  match depth {
    2 => [Ogre]
    3 => [Skeleton, Skeleton]
    4 => [Ogre, Skeleton]
    5 => [Guardian]
    _ => []
  }
}
