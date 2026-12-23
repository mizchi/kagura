///|
pub let columns : Int32 = 18

///|
pub let rows : Int32 = 11

///|
#derive(Eq, Debug)
pub(all) enum Ground {
  Meadow
  Path
  Soil
  Tree
  Cliff
  Pond
  House
  Shop
  Coop
  Pen
  MineMouth
}

///|
let layout : Array[String] = [
  "TTTTTTTTTTTTRRRRRR", "T.HH...CCPPP.RRMRR", "T.HH...CCPPP..R=RT", "...============...",
  "..#########..=.=.T", "T.#########..===..", "T.#########.SS=..T", "..#########.SS=...",
  "..#########..==..T", "T.#########..www..", "TT.....TTT..wwwwTT",
]

///|
pub fn inside(x : Int32, y : Int32) -> Bool {
  x >= 0 && x < columns && y >= 0 && y < rows
}

///|
fn index(x : Int32, y : Int32) -> Int32 {
  y * columns + x
}

///|
/// The valley's fixed ground. Outside it is all trees.
pub fn ground(x : Int32, y : Int32) -> Ground {
  if !inside(x, y) {
    return Tree
  }
  match layout[y][x].unsafe_to_char() {
    'T' => Tree
    'R' => Cliff
    'w' => Pond
    'H' => House
    'S' => Shop
    'C' => Coop
    'P' => Pen
    'M' => MineMouth
    '=' => Path
    '#' => Soil
    _ => Meadow
  }
}

///|
/// Where to stand to use a building.
pub fn Ground::door(self : Ground) -> (Int32, Int32)? {
  match self {
    House => Some((3, 3))
    Shop => Some((13, 8))
    Coop | Pen => Some((8, 3))
    MineMouth => Some((15, 2))
    _ => None
  }
}

///|
/// One cell of the field.
pub struct Plot {
  mut tilled : Bool
  mut crop : Crop?
  /// Watered nights since sowing, or since the last picking was set back.
  mut grown : Int32
  mut wet : Bool
  mut sprinkler : Bool
}

///|
fn Plot::new() -> Plot {
  { tilled: false, crop: None, grown: 0, wet: false, sprinkler: false, }
}

///|
/// Watered nights left before it can be picked; 0 when ripe or empty.
pub fn Plot::nights_left(self : Plot) -> Int32 {
  match self.crop {
    Some(crop) => (crop.info().nights - self.grown).max(0)
    None => 0
  }
}

///|
pub fn Plot::ripe(self : Plot) -> Bool {
  self.crop is Some(_) && self.nights_left() == 0
}

///|
/// A plant that will not grow tonight unless somebody waters it.
pub fn Plot::thirsty(self : Plot) -> Bool {
  self.crop is Some(_) && !self.ripe() && !self.wet
}

///|
/// The eight cells a sprinkler waters.
pub fn around(x : Int32, y : Int32) -> Array[(Int32, Int32)] {
  let cells : Array[(Int32, Int32)] = []
  for dy in -1..<=1 {
    for dx in -1..<=1 {
      if (dx != 0 || dy != 0) && ground(x + dx, y + dy) == Soil {
        cells.push((x + dx, y + dy))
      }
    }
  }
  cells
}
