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
/// One unit's place before a battle.
#derive(Debug, ToJson, FromJson)
pub(all) struct Post {
  kind : Int32
  stars : Int32
  cell : Int32
  items : Array[Int32]
}

///|
/// Everything one side brings to a battle. Two of these and a seed decide it,
/// whoever or whatever put them together.
#derive(Debug)
pub(all) struct Force {
  posts : Array[Post]
  relics : Array[Int32]
  /// Percent of extra hit points and of extra damage.
  health : Int32
  damage : Int32
}

///|
/// The same force on the other half of the board. Odd rows are shifted, so the
/// two halves are no exact mirror images: posts in neighboring rows can end up a
/// step nearer to each other or further apart.
pub fn Force::mirrored(self : Force) -> Force {
  {
    ..self,
    posts: self.posts.map(post => {
      let (column, row) = place_of(post.cell)
      { ..post, cell: cell_at(columns - 1 - column, row), }
    }),
  }
}

///|
/// Hit points and damage in percent, by stars.
let star_health : Array[Int32] = [100, 180, 330]

///|
let star_damage : Array[Int32] = [100, 160, 270]

///|
pub fn health_at(kind : Int32, stars : Int32) -> Int32 {
  roster[kind].hp * star_health[stars - 1] / 100
}

///|
/// Percent that a unit's dice count for.
pub fn damage_at(stars : Int32) -> Int32 {
  star_damage[stars - 1]
}

///|
pub struct Fighter {
  /// Index in `Battle::fighters`.
  id : Int32
  side : Side
  kind : Int32
  stars : Int32
  items : Array[Int32]
  /// Called during the battle rather than placed before it.
  summoned : Bool
  max_hp : Int32
  mut hp : Int32
  mut shield : Int32
  ac : Int32
  hit : Int32
  /// Flat damage added to attack dice.
  might : Int32
  /// Percent applied to everything it deals.
  strength : Int32
  /// Percent of extra spell power, and of extra healing given.
  power : Int32
  care : Int32
  range : Int32
  /// Percent of extra attack speed that never changes.
  pace : Int32
  critical_from : Int32
  /// Percent of the harm its attacks do that heals it, and of all harm it does.
  leech : Int32
  thirst : Int32
  /// Percent less damage taken, and healed every second.
  ward : Int32
  regrowth : Int32
  keen : Bool
  elusive : Bool
  /// The cell it stands on, or is walking to.
  mut cell : Int32
  mut from : Int32
  mut walking : Int32
  mut walk_ticks : Int32
  mut leaping : Bool
  mut focus : Int32
  /// Hundredths of a tick until the next attack.
  mut wait : Int32
  mut swinging : Int32
  mut casting : Int32
  mut target : Int32
  mut stunned : Int32
  mut blinded : Int32
  mut taunted : Int32
  mut taunter : Int32
  mut untouched : Int32
  mut hasted : Int32
  mut haste : Int32
  /// Attacks that made it faster, and armor it has lost.
  mut momentum : Int32
  mut sundered : Int32
  /// Its next attack is at an advantage.
  mut blessed : Bool
  /// Times it can still get up, and at what percent of its hit points.
  mut rises : Int32
  rise_percent : Int32
  mut breathed : Bool
  /// Ticks of the last events, for drawing.
  mut swung_at : Int32
  mut hurt_at : Int32
  mut cast_at : Int32
  mut fell_at : Int32
  mut dealt : Int32
  mut taken : Int32
  mut healed : Int32
}

///|
/// How long something that hinders lasts on this one.
fn Fighter::hindered(self : Fighter, ticks : Int32) -> Int32 {
  if self.holds(calm_amulet) {
    0
  } else if self.quirk(Boss) {
    ticks / 2
  } else {
    ticks
  }
}

///|
pub fn Fighter::alive(self : Fighter) -> Bool {
  self.hp > 0
}

///|
pub fn Fighter::nature(self : Fighter) -> Kind {
  roster[self.kind]
}

///|
fn Fighter::holds(self : Fighter, item : Int32) -> Bool {
  self.items.contains(item)
}

///|
fn Fighter::has(self : Fighter, item : Trait) -> Bool {
  self.nature().traits.contains(item)
}

///|
fn Fighter::quirk(self : Fighter, quirk : Quirk) -> Bool {
  self.nature().quirks.contains(quirk)
}

///|
/// Armor class right now.
pub fn Fighter::armor(self : Fighter) -> Int32 {
  self.ac - self.sundered
}

///|
/// Where it is drawn, in hexes and rows, and how high above the floor.
pub fn Fighter::position(self : Fighter) -> (Double, Double, Double) {
  let (x, y) = middle(self.cell)
  if self.walking == 0 {
    return (x, y, 0.0)
  }
  let (x0, y0) = middle(self.from)
  let left = self.walking.to_double() / self.walk_ticks.to_double()
  let hop = left * (1.0 - left) * 4.0
  (
    x + (x0 - x) * left,
    y + (y0 - y) * left,
    if self.leaping {
      hop
    } else {
      hop * 0.08
    },
  )
}

///|
/// Everything that works for one side as a whole.
priv struct Banner {
  levels : Array[Int32]
  relics : Array[Int32]
  health : Int32
  damage : Int32
  mut feather : Bool
}

///|
fn Banner::of(force : Force) -> Banner {
  let counts = count_traits(force.posts.map(post => post.kind))
  {
    levels: traits.map(item => item.level(counts[item.index()])),
    relics: force.relics,
    health: force.health,
    damage: force.damage,
    feather: force.relics.contains(phoenix_feather),
  }
}

///|
fn Banner::level(self : Banner, item : Trait) -> Int32 {
  self.levels[item.index()]
}

///|
fn Banner::amount(self : Banner, item : Trait) -> Int32 {
  item.amount(self.level(item))
}

///|
fn Banner::has(self : Banner, relic : Int32) -> Bool {
  self.relics.contains(relic)
}

///|
/// Sum over the items held of what each rune gives, counted once per rune in a
/// magic item.
fn rune_total(held : Array[Int32], rune : Int32) -> Int32 {
  let mut count = 0
  for item in held {
    match parts(item) {
      Some((a, b)) => count += (a == rune).to_int() + (b == rune).to_int()
      None => count += (item == rune).to_int()
    }
  }
  count
}

///|
fn Fighter::new(
  id : Int32,
  side : Side,
  post : Post,
  banner : Banner,
  summoned~ : Bool = false,
) -> Fighter {
  let nature = roster[post.kind]
  let born = (item : Trait) => nature.traits.contains(item)
  let holds = (item : Int32) => post.items.contains(item)
  let bonus = (yes : Bool, amount : Int32) => if yes { amount } else { 0 }
  let runes = (rune : Int32) => rune_total(post.items, rune)
  // The two columns nearest the middle count as the front.
  let (column, _) = place_of(post.cell)
  let front = match side {
    Ours => column >= half - 2 && !summoned
    Theirs => column < half + 2 && !summoned
  }
  let back = !front && !summoned
  let flat = health_at(post.kind, post.stars) +
    runes(2) * 20 +
    bonus(holds(giant_belt), 40)
  let percent = 100 +
    banner.health +
    bonus(holds(giant_belt), 30) +
    bonus(front && banner.has(giant_statue), 25)
  let max_hp = flat * percent / 100
  {
    id,
    side,
    kind: post.kind,
    stars: post.stars,
    items: post.items,
    summoned,
    max_hp,
    hp: max_hp,
    shield: 0,
    ac: nature.ac +
    runes(4) * 2 +
    bonus(born(Fighter), banner.amount(Fighter)) +
    bonus(front && banner.has(war_banner), 3),
    hit: nature.hit + runes(5) * 2 + banner.amount(Bard) + (post.stars - 1),
    might: runes(0) * 2 + bonus(holds(maul), 7),
    strength: (100 + banner.damage) *
    (100 + bonus(back && banner.has(spyglass), 20)) /
    100,
    power: runes(3) * 20 +
    bonus(holds(archmage_hat), 75) +
    banner.amount(Wizard),
    care: bonus(holds(holy_lamp), 60),
    range: nature.range + bonus(holds(far_bow), 2),
    pace: runes(1) * 12 + bonus(holds(swift_boots), 55),
    critical_from: if holds(cleaver) {
      18
    } else if banner.has(worn_die) {
      19
    } else {
      20
    },
    leech: bonus(holds(blood_axe), 30),
    thirst: bonus(banner.has(blood_cup), 10),
    ward: bonus(born(Dwarf), banner.amount(Dwarf)),
    regrowth: banner.amount(Cleric) +
    bonus(holds(sprout_ring), 3) +
    bonus(nature.quirks.contains(Regrows), 2),
    keen: holds(far_bow) ||
    banner.level(Elf) == 2 ||
    (born(Elf) && banner.level(Elf) == 1),
    elusive: holds(shadow_cloak) ||
    nature.quirks.contains(Misty) ||
    banner.level(Halfling) == 2 ||
    (born(Halfling) && banner.level(Halfling) == 1),
    cell: post.cell,
    from: post.cell,
    walking: 0,
    walk_ticks: 1,
    leaping: false,
    focus: bonus(holds(star_wand), 60),
    // A little apart, so a line does not strike as one.
    wait: 1200 + id * 137 % 900,
    swinging: 0,
    casting: 0,
    target: -1,
    stunned: 0,
    blinded: 0,
    taunted: 0,
    taunter: -1,
    untouched: 0,
    hasted: 0,
    haste: 0,
    momentum: 0,
    sundered: 0,
    blessed: false,
    rises: bonus(
      nature.quirks.contains(Undying) || (born(Orc) && banner.level(Orc) > 0),
      1,
    ),
    rise_percent: if born(Orc) {
      banner.amount(Orc)
    } else {
      35
    },
    breathed: false,
    swung_at: -1000,
    hurt_at: -1000,
    cast_at: -1000,
    fell_at: -1,
    dealt: 0,
    taken: 0,
    healed: 0,
  }
}

///|
/// Percent of normal speed right now.
fn Fighter::speed(self : Fighter, rage : Int32) -> Int32 {
  let song = if self.hasted > 0 { self.haste } else { 0 }
  let anger = if self.has(Barbarian) {
    rage * (self.max_hp - self.hp) / self.max_hp
  } else {
    0
  }
  let gale = if self.holds(gale_sword) { self.momentum * 5 } else { 0 }
  (100 + self.pace + song + anger + gale).min(320)
}
