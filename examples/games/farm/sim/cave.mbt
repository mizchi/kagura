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
/// The cells around the ladder, which are always open.
fn on_landing(x : Int32, y : Int32) -> Bool {
  x <= 3 && (y - cave_exit.1).abs() <= 1
}

///|
/// What each floor holds, and how many of each.
pub fn cave_ores(floor : Int32) -> Array[(Good, Int32)] {
  match floor {
    1 => [(Copper, 5), (Crystal, 1)]
    2 => [(Copper, 3), (Crystal, 3)]
    _ => [(Copper, 1), (Crystal, 2), (Gold, 2)]
  }
}

///|
/// Stamina to break one rock without the better pickaxe.
fn rock_cost(floor : Int32) -> Int32 {
  2 + floor * 2
}

///|
/// Everything is visible from the start: the puzzle is which way to dig, not
/// what is hidden.
fn Cave::new(rng : @random.Rng, floor : Int32) -> Cave {
  let cells : Array[CaveCell] = Array::makei(grid.size(), cell => {
    let (x, y) = grid.place(cell)
    if x == 0 || y == 0 || x == grid.columns - 1 || y == grid.rows - 1 {
      Wall
    } else if on_landing(x, y) || rng.percent(26) {
      Open
    } else {
      Rock
    }
  })
  let cave = { floor, cells, }
  cells[grid.cell(cave_exit.0, cave_exit.1)] = Exit
  if floor < cave_floors {
    cave.hide(rng, Stairs, from=13)
  }
  for ore in cave_ores(floor) {
    let from = match ore.0 {
      Copper => 4
      Crystal => 6
      _ => 9
    }
    for _ in 0..<ore.1 {
      cave.hide(rng, Ore(ore.0), from~)
    }
  }
  cave
}

///|
/// Put something on a free cell, at least `from` columns into the mine.
fn Cave::hide(
  self : Cave,
  rng : @random.Rng,
  thing : CaveCell,
  from~ : Int32,
) -> Unit {
  for ;; {
    let x = rng.range(from, grid.columns - 2)
    let y = rng.range(1, grid.rows - 2)
    if self.at(x, y) is (Open | Rock) && !on_landing(x, y) {
      self.cells[grid.cell(x, y)] = thing
      break
    }
  }
}

///|
pub fn Cave::at(self : Cave, x : Int32, y : Int32) -> CaveCell {
  if grid.contains(x, y) {
    self.cells[grid.cell(x, y)]
  } else {
    Wall
  }
}
