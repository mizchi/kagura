///|
fn walls(width : Int32, height : Int32, tile : Double, seed : Int32) -> Unit {
  let rng = @random.Rng::new(seed)
  let map = @terrain.Grid2D::make(width, height, Floor)
  let cells = Array::makei(width * height, i => {
    if rng.percent(18) {
      map.set(i % width, i / width, Wall)
      0
    } else {
      1 + i % 3
    }
  })
  let w = width.to_double() * tile
  let h = height.to_double() * tile
  // Some of the points are outside, and some exactly on the edge of a tile.
  let point = () => {
    if rng.percent(20) {
      (
        rng.range(-1, width + 1).to_double() * tile,
        rng.range(-1, height + 1).to_double() * tile,
      )
    } else {
      (rng.between(-0.1 * w, 1.1 * w), rng.between(-0.1 * h, 1.1 * h))
    }
  }
  let size = () => {
    if rng.percent(25) {
      0.0
    } else {
      rng.between(0.05, 2.5) * tile
    }
  }
  let spots = Array::makei(160, _ => {
    let (x, y) = point()
    (x, y, size())
  })
  let moves = Array::makei(160, _ => {
    let (x, y) = point()
    (x, y, rng.between(-tile, tile), rng.between(-tile, tile), size() * 0.4)
  })
  let lines = Array::makei(160, _ => {
    let (ax, ay) = point()
    let (bx, by) = if rng.percent(5) {
      (ax, ay)
    } else {
      (ax + rng.between(-4.0, 4.0) * tile, ay + rng.between(-4.0, 4.0) * tile)
    }
    (ax, ay, bx, by, size() * 0.3)
  })
  let views = Array::makei(24, _ => {
    let (x, y) = point()
    let others = Array::makei(rng.below(20), _ => {
      let (ox, oy) = point()
      (ox, oy, rng.percent(80))
    })
    (x, y, size() * 0.2, rng.between(1.0, 8.0) * tile, others)
  })
  let blocks = Array::makei(8, _ => {
    let (x, y) = point()
    (x, y, rng.between(0.0, 2.0) * tile)
  })
  let args : Json = [
    Json(width),
    Json(tile),
    Json(cells),
    Json(spots),
    Json(moves),
    Json(lines),
    Json(views),
    Json(blocks),
  ]
  let at = spots.map(p => @physics2d.grid_is_wall_at(map, p.0, p.1, tile))
  let touches = spots.map(p => {
    @physics2d.grid_check_wall_collision(map, p.0, p.1, p.2, tile)
  })
  let slides = moves.map(m => {
    @physics2d.grid_slide_move(map, m.0, m.1, m.2, m.3, m.4, tile)
  })
  let clear = lines.map(l => {
    @physics2d.grid_line_of_sight_clear(map, l.0, l.1, l.2, l.3, l.4, tile)
  })
  let nearest = views.map(v => {
    let (x, y, size, range, others) = v
    @physics2d.grid_find_nearest_visible_candidate_index(
      map,
      x,
      y,
      size,
      range,
      others.length(),
      i => others[i].2,
      i => others[i].0,
      i => others[i].1,
      tile,
    ).0
  })
  for b in blocks {
    @physics2d.append_circular_wall_blocker(map, b.0, b.1, b.2, tile)
  }
  let blocked = Array::makei(width * height, i => {
    map.get(i % width, i / width) == Wall
  })
  example("walls", args, [
    Json(at),
    Json(touches),
    Json(slides),
    Json(clear),
    Json(nearest),
    Json(blocked),
  ])
}
