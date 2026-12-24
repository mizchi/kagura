///|
#derive(Eq, Hash, Debug)
pub(all) enum Kind {
  Shield
  Blade
  Archer
  Spear
  Shadow
  Cannon
  Flame
  Healer
  Hammer
  Crossbow
  Frost
  Banner
  /// The last enemy. Never in the shop.
  Warlord
}

///|
/// Name used in snapshots.
pub fn Kind::name(self : Kind) -> String {
  match self {
    Shield => "shield"
    Blade => "blade"
    Archer => "archer"
    Spear => "spear"
    Shadow => "shadow"
    Cannon => "cannon"
    Flame => "flame"
    Healer => "healer"
    Hammer => "hammer"
    Crossbow => "crossbow"
    Frost => "frost"
    Banner => "banner"
    Warlord => "warlord"
  }
}

///|
/// What a unit has in common with others. Three homes and three crafts; every
/// unit has one of each.
#derive(Eq, Hash, Debug)
pub(all) enum Bond {
  Mountain
  Forest
  Harbor
  Steel
  Shot
  Spell
}

///|
pub let bonds : Array[Bond] = [Mountain, Forest, Harbor, Steel, Shot, Spell]

///|
/// Numbers of a one-star unit. Distances are in cells, times in ticks of 1/60 s.
pub(all) struct KindStats {
  cost : Int32
  hp : Int32
  attack : Int32
  period : Int32
  range : Int32
  /// Taken off every hit, down to 1 damage.
  armor : Int32
  /// Ticks to walk one cell.
  stride : Int32
  /// Ticks of visible preparation before the attack; 0 attacks at once.
  charge : Int32
  home : Bond
  craft : Bond
}

///|
/// Range of units that choose their target anywhere on the board.
pub let everywhere : Int32 = 8

///|
fn numbers(
  cost : Int32,
  home : Bond,
  craft : Bond,
  hp~ : Int32,
  attack~ : Int32,
  period~ : Int32,
  range~ : Int32 = 1,
  armor~ : Int32 = 0,
  stride~ : Int32 = 38,
  charge~ : Int32 = 0,
) -> KindStats {
  { cost, hp, attack, period, range, armor, stride, charge, home, craft, }
}

///|
pub fn Kind::stats(self : Kind) -> KindStats {
  match self {
    Shield => numbers(1, Mountain, Steel, hp=360, attack=9, period=56, armor=4)
    Blade => numbers(1, Forest, Steel, hp=250, attack=16, period=48, stride=34)
    Archer => numbers(1, Forest, Shot, hp=140, attack=14, period=54, range=5)
    Spear => numbers(1, Harbor, Steel, hp=205, attack=14, period=58, range=2)
    Shadow => numbers(2, Harbor, Steel, hp=210, attack=22, period=40, stride=28)
    Cannon =>
      numbers(
        2,
        Harbor,
        Shot,
        hp=165,
        attack=34,
        period=110,
        range=everywhere,
        charge=70,
      )
    Flame =>
      numbers(
        2,
        Mountain,
        Spell,
        hp=150,
        attack=30,
        period=100,
        range=everywhere,
        charge=70,
      )
    Healer => numbers(2, Forest, Spell, hp=165, attack=34, period=84, range=3)
    Hammer =>
      numbers(
        3,
        Mountain,
        Steel,
        hp=490,
        attack=32,
        period=86,
        armor=2,
        stride=48,
      )
    Crossbow =>
      numbers(
        3,
        Mountain,
        Shot,
        hp=165,
        attack=62,
        period=120,
        range=everywhere,
      )
    Frost =>
      numbers(
        3,
        Harbor,
        Spell,
        hp=175,
        attack=20,
        period=110,
        range=everywhere,
        charge=50,
      )
    Banner => numbers(3, Forest, Spell, hp=290, attack=10, period=60, range=5)
    Warlord =>
      numbers(
        0,
        Mountain,
        Steel,
        hp=2100,
        attack=54,
        period=120,
        range=2,
        armor=4,
        stride=52,
        charge=80,
      )
  }
}

///|
/// Everything the shop can offer, cheap first.
pub let recruits : Array[Kind] = [
  Shield,
  Blade,
  Archer,
  Spear,
  Shadow,
  Cannon,
  Flame,
  Healer,
  Hammer,
  Crossbow,
  Frost,
  Banner,
]

///|
pub let max_stars : Int32 = 3

///|
/// Hit points and attack grow by these percentages at each star.
let star_hp : Array[Int32] = [100, 185, 340]

///|
let star_attack : Array[Int32] = [100, 165, 280]

///|
pub fn Kind::hp(self : Kind, stars : Int32) -> Int32 {
  self.stats().hp * star_hp[stars - 1] / 100
}

///|
pub fn Kind::attack(self : Kind, stars : Int32) -> Int32 {
  self.stats().attack * star_attack[stars - 1] / 100
}

///|
/// Fights at range, so it belongs behind the others.
pub fn Kind::is_ranged(self : Kind) -> Bool {
  self.stats().range > 2
}

///|
/// Different kinds needed for the first and second step of a bond.
pub let bond_steps : Array[Int32] = [2, 3]

///|
/// 0, 1 or 2, from the number of different kinds that share the bond.
pub fn bond_level(kinds : Int32) -> Int32 {
  bond_steps.fold(init=0, (level, need) => level + (kinds >= need).to_int())
}

///|
/// What the whole team gains at each level. The unit depends on the bond:
/// percent of hit points, percent healed per second, percent of attack speed,
/// points of armor, percent of attack, percent of the commander's order.
pub fn Bond::amount(self : Bond, level : Int32) -> Int32 {
  let steps = match self {
    Mountain => [0, 15, 35]
    Forest => [0, 1, 2]
    Harbor => [0, 12, 28]
    Steel => [0, 2, 5]
    Shot => [0, 12, 28]
    Spell => [0, 50, 120]
  }
  steps[level]
}

///|
/// How many different kinds of each bond stand in a team. Two of the same kind
/// count once: a bond asks for variety, stars ask for repetition.
pub fn count_bonds(kinds : Array[Kind]) -> Array[Int32] {
  let seen : Array[Kind] = []
  let counts = bonds.map(_ => 0)
  for kind in kinds {
    if !seen.contains(kind) {
      seen.push(kind)
      let stats = kind.stats()
      for i, bond in bonds {
        if stats.home == bond || stats.craft == bond {
          counts[i] += 1
        }
      }
    }
  }
  counts
}

///|
/// The level each bond gives, in the order of `bonds`.
pub fn bond_levels(kinds : Array[Kind]) -> Array[Int32] {
  count_bonds(kinds).map(bond_level)
}
