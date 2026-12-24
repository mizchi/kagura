///|
/// A map and the terms of its battle.
pub(all) struct Stage {
  /// `.` plain, `f` forest, `m` mountain, `~` river, `=` bridge, `h` neutral
  /// house, `n` neutral factory, `B` `b` blue base and factory, `R` `r` red.
  rows : Array[String]
  blue : Array[(UnitKind, Int32, Int32)]
  red : Array[(UnitKind, Int32, Int32)]
  /// Where the side moving second gets one more infantry, blue then red.
  extra : ((Int32, Int32), (Int32, Int32))?
  /// What factories can build. Empty where there are none.
  market : Array[UnitKind]
  funds : Int32
  /// Turns each side gets before the houses are counted.
  limit : Int32
  /// How the computer plays Red here.
  foe : Brain
}

///|
fn Stage::grid(self : Stage) -> @grid2d.Grid {
  @grid2d.Grid::new(self.rows[0].length(), self.rows.length())
}

///|
/// The same army on the other side of a map that is symmetric about its center.
fn turned(
  blue : Array[(UnitKind, Int32, Int32)],
  columns : Int32,
  rows : Int32,
) -> Array[(UnitKind, Int32, Int32)] {
  blue.map(unit => (unit.0, columns - 1 - unit.1, rows - 1 - unit.2))
}

///|
pub let stages : Array[Stage] = [
  {
    rows: [
      "...f..m..", ".........", "..h.f....", "B.......R", "....f.h..", ".........",
      "..m..f...",
    ],
    blue: [
      (Infantry, 1, 2),
      (Infantry, 2, 3),
      (Infantry, 1, 4),
      (Infantry, 1, 3),
    ],
    red: [(Infantry, 4, 3), (Infantry, 7, 2), (Infantry, 7, 4)],
    extra: None,
    market: [],
    funds: 0,
    limit: 8,
    foe: { caution: 0.0, wobble: 200.0, },
  },
  {
    rows: [
      "..c..m...f...", ".B...m..f.h..", "...b....f....", ".f......h..f.", "c..f..h..f..d",
      ".f..h......f.", "....f....r...", "..h.f..m...R.", "...f...m..d..",
    ],
    blue: map2_army,
    red: turned(map2_army, 13, 9)[1:].to_owned(),
    extra: Some(((3, 4), (9, 4))),
    market: [Infantry, Tank],
    funds: 100,
    limit: 10,
    foe: { caution: 0.0, wobble: 150.0, },
  },
  {
    rows: [
      "..c..f.~..f....", ".B.....~.m..h..", "...b.m.=....f..", ".f..f..~.h....m",
      "c..m..fhf..m..d", "m....h.~..f..f.", "..f....=.m.r...", "..h..m.~.....R.",
      "....f..~.f..d..",
    ],
    blue: map3_army,
    red: turned(map3_army, 15, 9),
    extra: Some(((5, 4), (9, 4))),
    market: [Infantry, Rocketeer, Tank, Cannon],
    funds: 100,
    limit: 10,
    foe: { caution: 0.15, wobble: 100.0, },
  },
]

///|
let map2_army : Array[(UnitKind, Int32, Int32)] = [
  (Infantry, 1, 2),
  (Infantry, 3, 1),
  (Infantry, 1, 3),
  (Tank, 2, 1),
]

///|
let map3_army : Array[(UnitKind, Int32, Int32)] = [
  (Infantry, 2, 1),
  (Infantry, 1, 2),
  (Infantry, 3, 3),
  (Rocketeer, 4, 2),
  (Tank, 3, 1),
  (Cannon, 1, 3),
]

///|
fn parse(symbol : Char) -> (Terrain, Side?) {
  match symbol {
    'f' => (Forest, None)
    'm' => (Mountain, None)
    '~' => (River, None)
    '=' => (Bridge, None)
    'h' => (House, None)
    'c' => (House, Some(Blue))
    'd' => (House, Some(Red))
    'n' => (Factory, None)
    'b' => (Factory, Some(Blue))
    'r' => (Factory, Some(Red))
    'B' => (Base, Some(Blue))
    'R' => (Base, Some(Red))
    _ => (Plain, None)
  }
}
