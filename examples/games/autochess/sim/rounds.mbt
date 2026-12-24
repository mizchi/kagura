///|
/// A unit and the cell it starts the fight on. Columns 0 to 3 are the player's,
/// 4 to 7 the enemy's.
#derive(Eq, Debug)
pub(all) struct Post {
  kind : Kind
  stars : Int32
  column : Int32
  row : Int32
}

///|
pub let columns : Int32 = 8

///|
pub let rows : Int32 = 4

///|
/// Columns on each side.
pub let half : Int32 = 4

///|
/// What an enemy team asks of the player; picks its name and advice.
#derive(Eq, Debug)
pub(all) enum Theme {
  Scouts
  Pickets
  Volley
  Fire
  Ambush
  Rake
  Wall
  Frozen
  March
  Elite
  Final
}

///|
pub(all) struct Lineup {
  theme : Theme
  posts : Array[Post]
}

///|
/// Read a team drawn as four rows of four cells, front column first. A cell is
/// a letter and its stars, or "..".
fn lineup(theme : Theme, picture : Array[String]) -> Lineup {
  let posts : Array[Post] = []
  for row, line in picture {
    for column, cell in line.split(" ") {
      let cell = cell.to_owned()
      let kind = match cell.get_char(0).unwrap() {
        's' => Shield
        'b' => Blade
        'a' => Archer
        'p' => Spear
        'n' => Shadow
        'c' => Cannon
        'f' => Flame
        'h' => Healer
        'g' => Hammer
        'x' => Crossbow
        'i' => Frost
        't' => Banner
        'w' => Warlord
        _ => continue
      }
      posts.push({
        kind,
        stars: cell.code_unit_at(1).to_int() - '0',
        column: half + column,
        row,
      })
    }
  }
  { theme, posts, }
}

///|
/// The teams of each round. Where a round has two, the run's seed picks one.
/// Each asks about one thing: numbers, arrows, fire, the back row, a line.
let lineups : Array[Array[Lineup]] = [
  [lineup(Scouts, [".. .. .. ..", "b1 .. .. ..", ".. .. a1 ..", ".. .. .. .."])],
  [
    lineup(Pickets, ["b1 .. .. ..", ".. .. a1 ..", "b1 .. .. ..", ".. .. .. .."]),
    lineup(Pickets, [".. .. .. ..", "s1 .. .. ..", "p1 .. a1 ..", ".. .. .. .."]),
  ],
  [
    lineup(Volley, [".. .. .. ..", "s1 .. a1 ..", "s1 .. a1 ..", ".. .. a1 .."]),
    lineup(Volley, [".. .. a1 ..", "b1 .. a1 ..", "s1 .. a1 ..", ".. .. .. .."]),
  ],
  [
    lineup(Fire, ["b1 .. .. ..", "s2 .. .. f1", "b2 .. .. ..", ".. .. f1 .."]),
    lineup(Fire, [".. .. .. f1", "s2 .. .. ..", "p2 .. .. f1", "b1 .. .. .."]),
  ],
  [
    lineup(Ambush, ["n1 .. .. ..", "s2 .. a1 ..", "n1 .. .. ..", "b1 .. a1 .."]),
    lineup(Ambush, ["s2 .. .. ..", "n1 .. h1 ..", "n1 .. .. ..", "p1 .. a1 .."]),
  ],
  [
    lineup(Rake, ["s2 .. c1 ..", "b2 .. .. ..", "s2 .. c1 ..", "b2 .. a2 .."]),
    lineup(Rake, ["p2 .. .. c1", "s2 .. h1 ..", "b2 .. .. c1", "s1 .. a2 .."]),
  ],
  [
    lineup(Wall, ["s2 .. .. ..", "s2 .. h1 ..", "g1 .. .. ..", "b2 .. a2 .."]),
    lineup(Wall, ["g1 .. .. ..", "s2 .. .. h1", "s2 .. a2 ..", "b2 .. a1 .."]),
  ],
  [
    lineup(Ambush, ["n2 .. .. ..", "s2 .. .. f2", "n2 .. .. ..", "b2 .. h1 .."]),
    lineup(Fire, ["b2 .. .. f2", "s2 .. h1 ..", "p2 .. .. f2", "b2 .. .. .."]),
  ],
  [
    lineup(Frozen, ["b2 .. .. i1", "s2 .. h1 ..", "p2 .. a2 ..", "s2 .. .. c2"]),
    lineup(Frozen, ["s2 .. .. c2", "g1 .. .. i1", "b2 .. a2 ..", "s2 .. .. .."]),
  ],
  [
    lineup(March, ["b2 .. a2 ..", "s2 .. t1 a2", "g2 .. h1 ..", "p2 .. .. f1"]),
    lineup(March, ["g2 .. .. n1", "s2 .. a2 ..", "b2 .. t1 a2", "p2 .. c2 .."]),
  ],
  [
    lineup(Elite, ["g2 .. .. x1", "s2 .. i1 ..", "n2 .. .. f2", "b2 .. h1 .."]),
    lineup(Elite, ["n2 .. h1 ..", "g2 .. .. c2", "s2 .. .. ..", "b2 .. x1 f1"]),
  ],
  [lineup(Final, ["s2 .. .. a2", "w1 .. h1 ..", ".. .. .. f2", "s2 .. .. a2"])],
]

///|
pub let last_round : Int32 = 12

///|
/// Rules that open one at a time, so each is met when it first helps.
#derive(Eq, Debug)
pub(all) enum Feature {
  Orders
  Bonds
  Slots
  Interest
  Reroll
  Advance
  Ward
}

///|
pub let features : Array[Feature] = [
  Orders,
  Bonds,
  Slots,
  Interest,
  Reroll,
  Advance,
  Ward,
]

///|
/// The round a rule opens in: one each, from the second.
pub fn Feature::opens_at(self : Feature) -> Int32 {
  features.search(self).unwrap() + 2
}

///|
pub fn Feature::open(self : Feature, round : Int32) -> Bool {
  round >= self.opens_at()
}

///|
/// Extra hit points and attack of the enemy, in percent, on top of stars.
pub fn drill(round : Int32) -> Int32 {
  (round - 1) * 3 / 2
}

///|
/// The team of a round. Half the runs see it upside down, so where to stand is
/// read from the board rather than remembered.
fn enemy_team(round : Int32, rng : @random.Rng) -> Lineup {
  let choices = lineups[round - 1]
  let team = choices[rng.below(choices.length())]
  if rng.below(2) == 0 {
    return team
  }
  {
    ..team,
    posts: team.posts.map(post => { ..post, row: rows - 1 - post.row, }),
  }
}
