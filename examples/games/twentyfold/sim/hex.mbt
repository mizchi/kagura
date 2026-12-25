///|
/// The battlefield: rows of hexes, odd rows shifted half a hex to the right.
/// Our half is the left four columns, theirs the right four.
pub let columns : Int32 = 8

///|
pub let rows : Int32 = 5

///|
/// Columns that belong to one side before a battle.
pub let half : Int32 = 4

///|
pub let cells : Int32 = columns * rows

///|
pub fn cell_at(column : Int32, row : Int32) -> Int32 {
  row * columns + column
}

///|
/// Column and row of a cell.
pub fn place_of(cell : Int32) -> (Int32, Int32) {
  (cell % columns, cell / columns)
}

///|
fn axial(cell : Int32) -> (Int32, Int32) {
  let (column, row) = place_of(cell)
  (column - row / 2, row)
}

///|
fn measure(a : Int32, b : Int32) -> Int32 {
  let (aq, ar) = axial(a)
  let (bq, br) = axial(b)
  let (dq, dr) = (aq - bq, ar - br)
  (dq.abs() + dr.abs() + (dq + dr).abs()) / 2
}

///|
let distances : Array[Array[Int32]] = Array::makei(cells, a => {
  Array::makei(cells, b => measure(a, b))
})

///|
/// Steps between two cells.
pub fn distance(a : Int32, b : Int32) -> Int32 {
  distances[a][b]
}

///|
let beside : Array[Array[Int32]] = Array::makei(cells, a => {
  let near : Array[Int32] = []
  for b in 0..<cells {
    if distances[a][b] == 1 {
      near.push(b)
    }
  }
  near
})

///|
/// The two to six cells next to this one.
pub fn neighbors(cell : Int32) -> Array[Int32] {
  beside[cell]
}

///|
/// Every cell at most `radius` steps away, the cell itself first.
pub fn within(cell : Int32, radius : Int32) -> Array[Int32] {
  let near = [cell]
  for other in 0..<cells {
    if other != cell && distance(cell, other) <= radius {
      near.push(other)
    }
  }
  near
}

///|
/// Middle of a cell in units of one hex width and one row.
pub fn middle(cell : Int32) -> (Double, Double) {
  let (column, row) = place_of(cell)
  (column.to_double() + (row % 2).to_double() * 0.5, row.to_double())
}

///|
/// Cells a straight shot from one cell through another passes, up to `reach`
/// steps, the shooter's own cell left out.
pub fn line(from : Int32, through : Int32, reach : Int32) -> Array[Int32] {
  let (x0, y0) = middle(from)
  let (x1, y1) = middle(through)
  // Rows are 0.866 of a hex apart, so angles need the real height.
  let (dx, dy) = (x1 - x0, (y1 - y0) * 0.866)
  let length = (dx * dx + dy * dy).sqrt()
  if length < 0.01 {
    return []
  }
  let (dx, dy) = (dx / length, dy / length)
  let hit : Array[Int32] = []
  for cell in 0..<cells {
    let (x, y) = middle(cell)
    let (px, py) = (x - x0, (y - y0) * 0.866)
    let along = px * dx + py * dy
    let aside = (px * dy - py * dx).abs()
    if cell != from &&
      along > 0.3 &&
      aside < 0.52 &&
      distance(from, cell) <= reach {
      hit.push(cell)
    }
  }
  hit.sort_by((a, b) => distance(from, a) - distance(from, b))
  hit
}
