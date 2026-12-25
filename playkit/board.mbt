///|
/// Where a board of square cells is on the screen.
pub(all) struct Board {
  x : Double
  y : Double
  /// Side of a cell in pixels.
  cell : Double
  columns : Int32
  rows : Int32
}

///|
pub fn Board::width(self : Board) -> Double {
  self.columns.to_double() * self.cell
}

///|
pub fn Board::height(self : Board) -> Double {
  self.rows.to_double() * self.cell
}

///|
/// A place measured in cells from the top left corner, on the screen. The
/// middle of the first cell is `(0.5, 0.5)`.
pub fn Board::point(self : Board, place : (Double, Double)) -> (Double, Double) {
  (self.x + place.0 * self.cell, self.y + place.1 * self.cell)
}

///|
/// Top left corner of a cell.
pub fn Board::corner(
  self : Board,
  column : Int32,
  row : Int32,
) -> (Double, Double) {
  self.point((column.to_double(), row.to_double()))
}

///|
pub fn Board::center(
  self : Board,
  column : Int32,
  row : Int32,
) -> (Double, Double) {
  self.point((column.to_double() + 0.5, row.to_double() + 0.5))
}

///|
/// The other way round: a point on the screen, measured in cells.
pub fn Board::place(self : Board, x : Double, y : Double) -> (Double, Double) {
  ((x - self.x) / self.cell, (y - self.y) / self.cell)
}

///|
/// The cell under a point. It may be off the board.
pub fn Board::cell_at(self : Board, x : Double, y : Double) -> (Int32, Int32) {
  let (column, row) = self.place(x, y)
  (column.floor().to_int(), row.floor().to_int())
}

///|
/// Make the whole board one spot; `cell_at` then tells which cell was meant.
/// Returns whether the pointer is over it.
pub fn Board::area(self : Board, canvas : Canvas, id : String) -> Bool {
  canvas.area(id, self.x, self.y, self.width(), self.height())
}
