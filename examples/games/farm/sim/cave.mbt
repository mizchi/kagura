///|
#derive(Eq, Debug)
pub(all) enum CaveCell {
  Wall
  Open
  Rock
  Ore(Good)
  Stairs
  Exit
}

///|
/// One floor of the mine, the same size as the valley and new every morning.
pub struct Cave {
  floor : Int32
  cells : Array[CaveCell]
}

///|
/// Where the ladder up stands. The first step into the cave is right of it.
pub let cave_exit : (Int32, Int32) = (1, 5)

///|
/// Copper, crystals and gold on each floor.
pub fn cave_ores(floor : Int32) -> (Int32, Int32, Int32) {
  match floor {
    1 => (5, 1, 0)
    2 => (3, 3, 0)
    _ => (1, 2, 2)
  }
}

///|
/// Stamina to break one rock without the better pickaxe.
pub fn rock_cost(floor : Int32) -> Int32 {
  2 + floor * 2
}

///|
/// Everything is visible from the start: the puzzle is which way to dig, not
/// what is hidden.
fn Cave::new(rng : @random.Rng, floor : Int32) -> Cave {
  let cells : Array[CaveCell] = []
  for y in 0..<rows {
    for x in 0..<columns {
      let edge = x == 0 || y == 0 || x == columns - 1 || y == rows - 1
      let landing = x <= 3 && (y - cave_exit.1).abs() <= 1
      cells.push(
        if edge {
          Wall
        } else if landing || rng.percent(26) {
          Open
        } else {
          Rock
        },
      )
    }
  }
  let cave = { floor, cells, }
  fn put(cell : CaveCell, from : Int32, to : Int32) {
    for ;; {
      let x = from + rng.below(to - from + 1)
      let y = 1 + rng.below(rows - 2)
      if cave.at(x, y) is (Open | Rock) && !(x <= 3 && y >= 4 && y <= 6) {
        cave.cells[index(x, y)] = cell
        break
      }
    }
  }

  cave.cells[index(cave_exit.0, cave_exit.1)] = Exit
  if floor < cave_floors {
    put(Stairs, 13, 16)
  }
  let (copper, crystal, gold) = cave_ores(floor)
  for _ in 0..<copper {
    put(Ore(Copper), 4, 16)
  }
  for _ in 0..<crystal {
    put(Ore(Crystal), 6, 16)
  }
  for _ in 0..<gold {
    put(Ore(Gold), 9, 16)
  }
  cave
}

///|
pub fn Cave::at(self : Cave, x : Int32, y : Int32) -> CaveCell {
  if inside(x, y) {
    self.cells[index(x, y)]
  } else {
    Wall
  }
}
