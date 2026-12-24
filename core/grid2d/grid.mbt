///|
/// A board of cells. Cells are numbered row by row from the top left, so a
/// board's contents fit in one array indexed by cell.
#derive(Eq, Debug)
pub(all) struct Grid {
  columns : Int32
  rows : Int32
}

///|
pub fn Grid::new(columns : Int32, rows : Int32) -> Grid {
  { columns, rows, }
}

///|
pub fn Grid::size(self : Grid) -> Int32 {
  self.columns * self.rows
}

///|
pub fn Grid::contains(self : Grid, x : Int32, y : Int32) -> Bool {
  x >= 0 && x < self.columns && y >= 0 && y < self.rows
}

///|
/// The number of the cell at `(x, y)`, which must be on the board.
pub fn Grid::cell(self : Grid, x : Int32, y : Int32) -> Int32 {
  y * self.columns + x
}

///|
/// The column and row of a cell.
pub fn Grid::place(self : Grid, cell : Int32) -> (Int32, Int32) {
  (cell % self.columns, cell / self.columns)
}

///|
/// Steps between two cells when only straight steps count.
pub fn Grid::manhattan(self : Grid, a : Int32, b : Int32) -> Int32 {
  let ((ax, ay), (bx, by)) = (self.place(a), self.place(b))
  (ax - bx).abs() + (ay - by).abs()
}

///|
/// Steps between two cells when a diagonal step counts one too.
pub fn Grid::chebyshev(self : Grid, a : Int32, b : Int32) -> Int32 {
  let ((ax, ay), (bx, by)) = (self.place(a), self.place(b))
  (ax - bx).abs().max((ay - by).abs())
}

///|
/// The four straight steps.
pub let four : Array[(Int32, Int32)] = [(-1, 0), (1, 0), (0, -1), (0, 1)]

///|
/// The eight steps, straight ones first.
pub let eight : Array[(Int32, Int32)] = [
  (-1, 0),
  (1, 0),
  (0, -1),
  (0, 1),
  (-1, -1),
  (1, -1),
  (-1, 1),
  (1, 1),
]

///|
/// Visit the cells one step from `cell` that are on the board, in the order of
/// `steps`.
pub fn Grid::each_beside(
  self : Grid,
  cell : Int32,
  visit : (Int32) -> Unit,
  steps~ : Array[(Int32, Int32)] = four,
) -> Unit {
  let (x, y) = self.place(cell)
  for step in steps {
    if self.contains(x + step.0, y + step.1) {
      visit(self.cell(x + step.0, y + step.1))
    }
  }
}

///|
/// Visit the cells strictly between two others on the straight line from `a` to
/// `b`, while `go` allows it. Returns whether the far end was reached.
///
/// The line from `b` to `a` may take other cells. For a rule that must work
/// both ways, such as who sees whom, ask in both directions.
pub fn Grid::walk_line(
  self : Grid,
  a : Int32,
  b : Int32,
  go : (Int32) -> Bool,
) -> Bool {
  let ((x0, y0), (x1, y1)) = (self.place(a), self.place(b))
  let (dx, dy) = ((x1 - x0).abs(), (y1 - y0).abs())
  let (sx, sy) = (if x1 > x0 { 1 } else { -1 }, if y1 > y0 { 1 } else { -1 })
  let mut error = dx - dy
  let mut x = x0
  let mut y = y0
  while x != x1 || y != y1 {
    if (x != x0 || y != y0) && !go(self.cell(x, y)) {
      return false
    }
    let twice = error * 2
    if twice > -dy {
      error -= dy
      x += sx
    }
    if twice < dx {
      error += dx
      y += sy
    }
  }
  true
}
