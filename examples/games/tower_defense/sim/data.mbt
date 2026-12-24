///|
#derive(Eq, Debug)
pub(all) enum TowerKind {
  Bow
  Cannon
  Frost
}

///|
#derive(Eq, Debug)
pub(all) enum EnemyKind {
  Goblin
  Rat
  Wolf
  Knight
  Ogre
}

///|
/// Numbers of one tower at one level. Distances are in cells, times in ticks of
/// 1/60 s.
pub(all) struct TowerStats {
  /// Price of reaching this level from the one before it.
  cost : Int32
  damage : Int32
  range : Double
  period : Int32
}

///|
pub let max_level : Int32 = 3

///|
pub fn TowerKind::stats(self : TowerKind, level : Int32) -> TowerStats {
  let table : Array[TowerStats] = match self {
    Bow =>
      [
        { cost: 50, damage: 7, range: 2.6, period: 28, },
        { cost: 45, damage: 12, range: 2.8, period: 26, },
        { cost: 90, damage: 20, range: 3.1, period: 22, },
      ]
    Cannon =>
      [
        { cost: 90, damage: 16, range: 2.2, period: 90, },
        { cost: 80, damage: 30, range: 2.4, period: 86, },
        { cost: 140, damage: 54, range: 2.6, period: 80, },
      ]
    Frost =>
      [
        { cost: 70, damage: 2, range: 1.9, period: 60, },
        { cost: 60, damage: 4, range: 2.2, period: 56, },
        { cost: 100, damage: 8, range: 2.6, period: 50, },
      ]
  }
  table[level - 1]
}

///|
/// Wave after which the player may build it. One new thing at a time.
pub fn TowerKind::unlocked_at(self : TowerKind) -> Int32 {
  match self {
    Bow => 0
    Cannon => 2
    Frost => 3
  }
}

///|
pub let tower_kinds : Array[TowerKind] = [Bow, Cannon, Frost]

///|
/// Radius of a cannon blast.
pub let splash : Double = 0.95

///|
/// Speed left to a chilled enemy.
let chill : Double = 0.5

///|
let chill_ticks : Int32 = 80

///|
pub(all) struct EnemyStats {
  hp : Int32
  /// Cells per second.
  speed : Double
  /// Taken off every hit, down to 1 damage.
  armor : Int32
  bounty : Int32
  /// Lives lost when it gets through.
  harm : Int32
}

///|
pub fn EnemyKind::stats(self : EnemyKind) -> EnemyStats {
  match self {
    Goblin => { hp: 26, speed: 1.35, armor: 0, bounty: 5, harm: 1, }
    Rat => { hp: 11, speed: 1.7, armor: 0, bounty: 2, harm: 1, }
    Wolf => { hp: 24, speed: 2.6, armor: 0, bounty: 5, harm: 1, }
    Knight => { hp: 70, speed: 1.0, armor: 8, bounty: 12, harm: 2, }
    Ogre => { hp: 900, speed: 0.72, armor: 4, bounty: 80, harm: 8, }
  }
}

///|
/// One group of a wave: `count` enemies, one every `gap` ticks, from `delay`.
pub(all) struct Group {
  kind : EnemyKind
  count : Int32
  gap : Int32
  delay : Int32
}

///|
fn group(kind : EnemyKind, count : Int32, gap : Int32, delay : Int32) -> Group {
  { kind, count, gap, delay, }
}

///|
/// Each wave asks one question: numbers, crowds, speed, armor, then mixtures.
pub let waves : Array[Array[Group]] = [
  [group(Goblin, 8, 60, 0)],
  [group(Goblin, 14, 44, 0)],
  [group(Rat, 26, 16, 0)],
  [group(Wolf, 9, 40, 0), group(Goblin, 6, 50, 200)],
  [group(Knight, 5, 100, 0), group(Goblin, 8, 40, 120)],
  [group(Rat, 40, 12, 0), group(Wolf, 14, 26, 240)],
  [group(Knight, 9, 80, 0), group(Goblin, 14, 34, 200)],
  [group(Wolf, 26, 20, 0), group(Knight, 8, 70, 200)],
  [group(Rat, 40, 12, 0), group(Knight, 11, 60, 150), group(Wolf, 18, 22, 500)],
  [
    group(Goblin, 12, 40, 0),
    group(Ogre, 1, 1, 260),
    group(Rat, 36, 14, 420),
    group(Knight, 6, 80, 700),
  ],
]

///|
/// Hit points grow with the wave; bounties do not.
pub fn toughness(wave : Int32) -> Double {
  1.0 + (wave - 1).to_double() * 0.34
}
