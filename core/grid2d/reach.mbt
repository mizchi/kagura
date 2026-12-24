///|
/// Cheapest ways from one cell to every cell it can get to.
pub struct Reach {
  start : Int32
  /// What it costs to get to each cell, or -1 where there is no way.
  cost : Array[Int32]
  /// The cells it gets to, cheapest first, beginning with the start.
  order : Array[Int32]
  priv from : Array[Int32]
}

///|
/// Spread out from `start`. `enter` is the cost of stepping onto a cell, a
/// small whole number of at least 1, or None for a cell that cannot be entered;
/// it is not asked about the start. `budget` is the most a way may cost.
///
/// Of two equally cheap ways, the one through the cell reached first wins, and
/// among the cells beside it the one earlier in `steps`. The result therefore
/// depends on the order of `steps`, and on nothing else.
pub fn Grid::spread(
  self : Grid,
  start : Int32,
  enter : (Int32) -> Int32?,
  steps~ : Array[(Int32, Int32)] = four,
  budget~ : Int32 = 0x3fffffff,
) -> Reach {
  let cost = Array::make(self.size(), -1)
  let from = Array::make(self.size(), -1)
  let order : Array[Int32] = []
  cost[start] = 0
  // Cells to settle, by what they cost. Costs are small, so growing one level
  // at a time visits them in order without a queue to keep sorted.
  let levels : Array[Array[Int32]] = [[start]]
  for level = 0; level < levels.length(); level = level + 1 {
    for cell in levels[level] {
      // A cheaper way was found after it was queued here.
      if cost[cell] != level {
        continue
      }
      order.push(cell)
      let x = cell % self.columns
      let y = cell / self.columns
      for step in steps {
        let nx = x + step.0
        let ny = y + step.1
        if !self.contains(nx, ny) {
          continue
        }
        let next = self.cell(nx, ny)
        // No step costs less than 1, so most neighbors need no question.
        let known = cost[next]
        if known >= 0 && known <= level + 1 {
          continue
        }
        guard enter(next) is Some(price) else { continue }
        let total = level + price
        if total <= budget && (known < 0 || total < known) {
          cost[next] = total
          from[next] = cell
          while levels.length() <= total {
            levels.push([])
          }
          levels[total].push(next)
        }
      }
    }
  }
  { start, cost, order, from, }
}

///|
pub fn Reach::contains(self : Reach, cell : Int32) -> Bool {
  self.cost[cell] >= 0
}

///|
/// The cells walked through to get to `to`: the start is left out, `to` is the
/// last. Empty when `to` is the start or out of reach.
pub fn Reach::path(self : Reach, to : Int32) -> Array[Int32] {
  let path : Array[Int32] = []
  let mut at = to
  while self.from[at] >= 0 {
    path.push(at)
    at = self.from[at]
  }
  path.rev_in_place()
  path
}

///|
/// The nearest cell that `wanted` accepts, the start included. Among equally
/// near ones, the first that was reached.
pub fn Reach::nearest(self : Reach, wanted : (Int32) -> Bool) -> Int32? {
  self.order.iter().find_first(wanted)
}
