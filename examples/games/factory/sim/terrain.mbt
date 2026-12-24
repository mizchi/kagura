///|
pub let columns : Int32 = 20

///|
pub let rows : Int32 = 12

///|
#derive(Eq, Debug)
pub(all) enum Ground {
  Grass
  Rock
  Water
  Ore(Item)
}

///|
/// The valley, drawn for one orientation; `Site::new` mirrors it.
///
/// `i` iron, `c` copper, `k` coal, `#` rock, `~` water, `D` depot, `M` the miner
/// that is already there.
let map : Array[String] = [
  "..............##....", ".iii................", ".iii...........#....", ".iiM................",
  "....................", "#......~~........DD.", "##.....~~........DD.", "....................",
  ".ccc................", ".ccc...........#....", ".ccc.....kkk........", ".........kkk..##....",
]

///|
/// Where things are in this game.
pub struct Site {
  ground : Array[Ground]
  /// Top left cell of the 2x2 depot.
  depot : (Int32, Int32)
  first_miner : (Int32, Int32)
  flip_x : Bool
  flip_y : Bool
}

///|
pub fn inside(x : Int32, y : Int32) -> Bool {
  x >= 0 && x < columns && y >= 0 && y < rows
}

///|
/// The seed picks one of four mirror images, so a layout that works once is
/// known to work in all of them.
pub fn Site::new(seed : Int32) -> Site {
  let flip_x = (seed & 1) == 1
  let flip_y = (seed & 2) == 2
  let ground = Array::make(columns * rows, Grass)
  let mut depot = (columns, rows)
  let mut first_miner = (0, 0)
  for row, line in map {
    for column in 0..<columns {
      let x = if flip_x { columns - 1 - column } else { column }
      let y = if flip_y { rows - 1 - row } else { row }
      ground[y * columns + x] = match line[column] {
        'i' => Ore(IronOre)
        'c' => Ore(CopperOre)
        'k' => Ore(Coal)
        '#' => Rock
        '~' => Water
        'M' => {
          first_miner = (x, y)
          Ore(IronOre)
        }
        'D' => {
          depot = (depot.0.min(x), depot.1.min(y))
          Grass
        }
        _ => Grass
      }
    }
  }
  { ground, depot, first_miner, flip_x, flip_y, }
}

///|
pub fn Site::ground_at(self : Site, x : Int32, y : Int32) -> Ground {
  if inside(x, y) {
    self.ground[y * columns + x]
  } else {
    Rock
  }
}

///|
/// Directions are 0 east, 1 south, 2 west, 3 north.
pub let steps : Array[(Int32, Int32)] = [(1, 0), (0, 1), (-1, 0), (0, -1)]

///|
pub fn opposite(direction : Int32) -> Int32 {
  (direction + 2) % 4
}

///|
/// Direction from a cell to its neighbor.
fn heading(from : (Int32, Int32), to : (Int32, Int32)) -> Int32 {
  if to.0 > from.0 {
    0
  } else if to.0 < from.0 {
    2
  } else if to.1 > from.1 {
    1
  } else {
    3
  }
}
