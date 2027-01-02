///|
/// Emit both the input and Kagura's answer. No stored snapshots.
fn example(name : String, args : Json, expected : Json) -> Unit {
  let row : Json = [Json(name), args, expected]
  println(row.stringify())
}

///|
fn timing() -> Unit {
  for seed in [0, 1, -1, 2147483647, -2147483648] {
    let r = @random.Rng::new(seed)
    let draws = Array::makei(64, _ => r.below(1000))
    let empty = [r.below(0), r.range(4, 3), r.below(-3)]
    let cards = Array::makei(20, i => i)
    r.shuffle(cards)
    let unit = r.unit()
    let between = r.between(-2.0, 3.0)
    let chance = r.chance(0.625)
    let picks = Array::makei(10, _ => r.weighted([0, 3, 1, 0, 4]))
    let percents = [r.percent(0), r.percent(100), r.percent(25)]
    example("rng", Json(seed), [
      Json(draws),
      Json(empty),
      Json(cards),
      Json(unit),
      Json(between),
      Json(chance),
      Json(picks),
      Json(percents),
      Json(r.range(-100, 99)),
    ])
  }
  let rng = @random.Rng::new(60)
  let elapsed = Array::makei(512, i => {
    match i % 64 {
      0 => -1.0
      1 => 0.0
      2 => 250.0
      _ => rng.between(5.0, 35.0)
    }
  })
  for (tps, limit) in [(60, 5), (120, 3), (0, -1)] {
    let cfg = @core.new_fixed_step_config(tps, limit)
    for paced in [false, true] {
      let mut state = @core.initial_fixed_step_state()
      let steps = elapsed.map(ms => {
        let result = if paced {
          @core.pace_updates(state, ms, cfg)
        } else {
          @core.step_fixed_timestep(state, ms, cfg)
        }
        state = result.next_state
        [
          Json(result.updates),
          Json(result.alpha),
          Json(state.accumulator_ms),
          Json(state.tick),
        ]
      })
      example(
        if paced {
          "pace_updates"
        } else {
          "step_fixed_timestep"
        },
        [Json(tps), Json(limit), Json(elapsed)],
        Json(steps),
      )
    }
  }
}

///|
fn buttons() -> Unit {
  let latch = @inputstate.PressLatch::new()
  let keys = @inputstate.new_key_input_state()
  let frames : Array[(Array[Int32], Array[Int32])] = [
    ([32, 32, 340], [32, 340]),
    ([32], []),
    ([], [32, 511]),
    ([], []),
    ([], []),
    ([0], [0]),
    ([0], [0]),
    ([0], []),
    ([], []),
  ]
  let ids = [0, 32, 340, 511]
  let expected = frames.map(pair => {
    let down = latch.take(pair.0, pair.1)
    @inputstate.update_key_input_state(
      keys,
      @core.new_input_snapshot(0.0, 0.0, 0.0, 0.0, down),
    )
    ids.map(k => {
      [
        Json(@inputstate.is_key_pressed(keys, k)),
        Json(@inputstate.is_key_just_pressed(keys, k)),
        Json(@inputstate.is_key_just_released(keys, k)),
        Json(@inputstate.key_press_duration(keys, k)),
      ]
    })
  })
  example("buttons", [Json(ids), Json(frames)], Json(expected))
}

///|
fn board(width : Int32, height : Int32, seed : Int32) -> Unit {
  let rng = @random.Rng::new(seed)
  let grid = @grid2d.Grid::new(width, height)
  let terrain = @terrain.Grid2D::make(width, height, Floor)
  let prices = Array::makei(grid.size(), i => {
    if rng.percent(25) && i != 0 && i != grid.size() - 1 {
      terrain.set(i % width, i / width, Wall)
      0
    } else {
      1 + i % 3
    }
  })
  let goal = grid.size() - 1
  let path = @pathfind.find_path(terrain, { x: 0, y: 0, }, {
      x: width - 1,
      y: height - 1,
    })
    .unwrap_or([])
    .map(p => grid.cell(p.x, p.y))
  let enter = i => if prices[i] == 0 { None } else { Some(prices[i]) }
  let all = grid.spread(0, enter, steps=@grid2d.eight)
  let start = grid.cell(width / 2, height / 2)
  let near = grid.spread(start, enter, budget=20)
  let lines_rng = @random.Rng::new(seed + grid.size())
  let endpoints = Array::makei(256, _ => {
    (lines_rng.below(grid.size()), lines_rng.below(grid.size()))
  })
  let lines = endpoints.map(pair => {
    let (a, b) = pair
    let visited = []
    let reached = grid.walk_line(a, b, i => {
      visited.push(i)
      prices[i] > 0
    })
    [
      Json(visited),
      Json(reached),
      Json(grid.manhattan(a, b)),
      Json(grid.chebyshev(a, b)),
    ]
  })
  example("board", [Json(width), Json(prices), Json(start), Json(endpoints)], [
    Json(path),
    Json(all.cost),
    Json(all.order),
    Json(all.path(goal)),
    Json(near.cost),
    Json(near.order),
    Json(near.path(goal)),
    Json(near.contains(goal)),
    Json(near.nearest(i => i % 7 == 0)),
    Json(lines),
  ])
}

///|
fn packing() -> Unit {
  let rng = @random.Rng::new(384)
  let allocator = @packing2d.new_maxrects_allocator(512, 384)
  let sizes = Array::makei(480, _ => [rng.range(1, 40), rng.range(1, 56)])
  let placed = sizes.map(size => {
    match allocator.insert(size[0], size[1]) {
      Some(at) => [at.x, at.y]
      None => []
    }
  })
  example("pack", [512, 384, Json(sizes)], Json(placed))
}

///|
fn main {
  timing()
  buttons()
  for seed in 32..<=35 {
    board(64, 48, seed)
  }
  board(9, 17, 41)
  board(1, 1, 1)
  packing()
  for seed in 1..<=4 {
    walls(24, 18, 1.0, seed)
    walls(13, 9, 16.0, seed)
    walls(7, 11, 0.3, seed)
  }
  geometry()
  moving_bodies()
  angles()
  joints()
  rotated_boxes()
  kinematics()
  worlds3d()
  turning_worlds3d()
  joints3d()
  pile(1, 30.0)
  pile(4, 0.0)
  pile(8, 30.0)
  pile(16, 30.0)
  simulate(
    [(0.0, -0.5, 12.0, 0.5)],
    [
      (-3.0, 0.6, 4.0, 0.0, 0.6, 1.5, 0.2, -4.0),
      (3.0, 0.4, -3.0, 1.0, 0.4, 0.5, 0.1, 2.0),
      (0.0, 6.0, 0.0, 0.0, 0.75, 3.0, 0.4, 0.0),
    ],
    30.0,
  )
}
