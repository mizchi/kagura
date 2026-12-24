///|
/// A board drawn in text: `#` is a wall, a digit is what it costs to enter.
fn read(lines : Array[String]) -> (@grid2d.Grid, (Int32) -> Int32?) {
  let grid = @grid2d.Grid::new(lines[0].length(), lines.length())
  let enter = (cell : Int32) => {
    let (x, y) = grid.place(cell)
    match lines[y][x] {
      '#' => None
      code => Some(code.to_int() - '0')
    }
  }
  (grid, enter)
}

///|
test "cells are numbered row by row" {
  let grid = @grid2d.Grid::new(5, 3)
  assert_eq(grid.size(), 15)
  assert_eq(grid.cell(4, 1), 9)
  assert_eq(grid.place(9), (4, 1))
  assert_true(grid.contains(4, 2))
  for outside in [(-1, 0), (0, -1), (5, 0), (0, 3)] {
    assert_false(grid.contains(outside.0, outside.1))
  }
}

///|
test "distances" {
  let grid = @grid2d.Grid::new(10, 10)
  let (a, b) = (grid.cell(1, 2), grid.cell(4, 8))
  assert_eq(grid.manhattan(a, b), 9)
  assert_eq(grid.chebyshev(a, b), 6)
}

///|
test "cells beside the edge have fewer neighbours" {
  let grid = @grid2d.Grid::new(3, 3)
  let beside = (cell, steps) => {
    let cells : Array[Int32] = []
    grid.each_beside(cell, steps~, next => cells.push(next))
    cells
  }
  @debug.assert_eq(beside(0, @grid2d.four), [1, 3])
  @debug.assert_eq(beside(4, @grid2d.four), [3, 5, 1, 7])
  @debug.assert_eq(beside(0, @grid2d.eight), [1, 3, 4])
  assert_eq(beside(4, @grid2d.eight).length(), 8)
}

///|
test "a line visits what lies between, and can be stopped" {
  let grid = @grid2d.Grid::new(6, 4)
  let seen : Array[Int32] = []
  assert_true(
    grid.walk_line(grid.cell(0, 0), grid.cell(5, 2), cell => {
      seen.push(cell)
      true
    }),
  )
  @debug.assert_eq(seen.map(cell => grid.place(cell)), [
    (1, 0),
    (2, 1),
    (3, 1),
    (4, 2),
  ])
  assert_false(grid.walk_line(0, 5, cell => cell != 3))
  // Neighbours have nothing between them.
  assert_true(grid.walk_line(0, 7, _ => false))
}

///|
test "the cheap way round beats the short way through" {
  let (grid, enter) = read(["11111", "1###1", "19991", "11111"])
  let reach = grid.spread(grid.cell(0, 2), enter)
  let to = grid.cell(4, 2)
  assert_eq(reach.cost[to], 6)
  @debug.assert_eq(reach.path(to).map(cell => grid.place(cell)), [
    (0, 3),
    (1, 3),
    (2, 3),
    (3, 3),
    (4, 3),
    (4, 2),
  ])
}

///|
test "a budget and walls limit the reach" {
  let (grid, enter) = read(["111#1", "121#1"])
  let reach = grid.spread(0, enter, budget=2)
  @debug.assert_eq(reach.cost, [0, 1, 2, -1, -1, 1, -1, -1, -1, -1])
  @debug.assert_eq(reach.order, [0, 1, 5, 2])
  let all = grid.spread(0, enter)
  assert_false(all.contains(4))
  assert_true(all.path(4).is_empty())
  assert_true(all.path(0).is_empty())
}

///|
test "the order of steps settles ties" {
  let (grid, enter) = read(["11", "11"])
  let to = grid.cell(1, 1)
  let across = grid.spread(0, enter, steps=[(1, 0), (0, 1)])
  let down = grid.spread(0, enter, steps=[(0, 1), (1, 0)])
  @debug.assert_eq(across.path(to), [1, 3])
  @debug.assert_eq(down.path(to), [2, 3])
}

///|
test "the nearest wanted cell" {
  let (grid, enter) = read(["11111", "11111"])
  let reach = grid.spread(2, enter)
  assert_true(reach.nearest(cell => cell % 5 == 4) is Some(4))
  assert_true(reach.nearest(_ => true) is Some(2))
  assert_true(reach.nearest(_ => false) is None)
}

///|
/// Repeat single improvements until none is left: slow, and plainly right.
fn costs(
  grid : @grid2d.Grid,
  start : Int32,
  enter : (Int32) -> Int32?,
  steps : Array[(Int32, Int32)],
) -> Array[Int32] {
  let cost = Array::make(grid.size(), -1)
  cost[start] = 0
  let mut going = true
  while going {
    going = false
    for cell in 0..<grid.size() {
      guard cost[cell] >= 0 else { continue }
      grid.each_beside(cell, steps~, next => {
        if enter(next) is Some(price) &&
          (cost[next] < 0 || cost[cell] + price < cost[next]) {
          cost[next] = cost[cell] + price
          going = true
        }
      })
    }
  }
  cost
}

///|
test "on random boards, costs are the cheapest and paths add up to them" {
  let rng = @random.Rng::new(4)
  for steps in [@grid2d.four, @grid2d.eight] {
    for _ in 0..<60 {
      let grid = @grid2d.Grid::new(rng.range(1, 9), rng.range(1, 7))
      let prices = Array::makei(grid.size(), _ => {
        if rng.percent(25) {
          None
        } else {
          Some(rng.pick([1, 1, 1, 2, 12]))
        }
      })
      let start = rng.below(grid.size())
      let reach = grid.spread(start, cell => prices[cell], steps~)
      @debug.assert_eq(
        reach.cost,
        costs(grid, start, cell => prices[cell], steps),
      )
      assert_eq(
        reach.order.length(),
        reach.cost.iter().filter(cost => cost >= 0).count(),
      )
      for i in 1..<reach.order.length() {
        assert_true(
          reach.cost[reach.order[i - 1]] <= reach.cost[reach.order[i]],
        )
        let to = reach.order[i]
        let mut at = start
        let mut spent = 0
        for cell in reach.path(to) {
          assert_true(
            if steps.length() == 4 {
              grid.manhattan(at, cell) == 1
            } else {
              grid.chebyshev(at, cell) == 1
            },
          )
          spent += prices[cell].unwrap()
          at = cell
        }
        assert_eq((at, spent), (to, reach.cost[to]))
      }
    }
  }
}
