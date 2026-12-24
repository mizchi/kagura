///|
/// Where a stop is on the map. The way leads from left to right.
fn node_point(node : @sim.Node) -> (Double, Double) {
  if node.place == Boss {
    return (1010.0, 372.0)
  }
  let sway = ((node.row * 37 + node.lane * 53) % 5 - 2).to_double()
  (
    300.0 + node.row.to_double() * 98.0,
    228.0 + node.lane.to_double() * 92.0 + sway * 6.0,
  )
}

///|
let entrance : (Double, Double) = (218.0, 366.0)

///|
fn place_color(place : @sim.Place) -> Int32 {
  match place {
    Fight => 0x9a5a3a
    Elite => 0x7c2f45
    Treasure => 0xc08a1e
    Camp => 0xc4622a
    Event => 0x3f7f8c
    Merchant => 0x5a8a3c
    Boss => 0x6a1f28
  }
}

///|
/// A row of dots from one place to another.
fn trail_line(
  canvas : @kit.Canvas,
  from : (Double, Double),
  to : (Double, Double),
  color : Int32,
  size : Double,
  alpha : Double,
) -> Unit {
  let (dx, dy) = (to.0 - from.0, to.1 - from.1)
  let length = (dx * dx + dy * dy).sqrt()
  let count = ((length - 56.0) / 11.0).to_int()
  for i in 0..<count {
    let at = (28.0 + (i.to_double() + 0.5) * 11.0) / length
    canvas.circle(from.0 + dx * at, from.1 + dy * at, size, color, alpha~)
  }
}

///|
fn Twentyfold::draw_map(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  guard self.run is Some(run) else { return }
  ground(canvas, map_picture)
  let paths = run.paths()
  let here = if run.at < 0 { entrance } else { node_point(run.nodes[run.at]) }
  for from, node in run.nodes {
    for to in node.next {
      let walked = run.trail.contains(from) && run.trail.contains(to)
      let next = from == run.at
      trail_line(
        canvas,
        node_point(node),
        node_point(run.nodes[to]),
        if walked || next {
          berry
        } else {
          0x8a6a48
        },
        if walked || next {
          3.0
        } else {
          2.2
        },
        if walked || next {
          0.95
        } else {
          0.6
        },
      )
    }
  }
  if run.at < 0 {
    for to in paths {
      trail_line(canvas, entrance, node_point(run.nodes[to]), berry, 3.0, 0.95)
    }
  }
  icon(
    canvas,
    stairs_icon,
    entrance.0 - 18.0,
    entrance.1 - 18.0,
    36.0,
    tint=twig,
  )
  for index, node in run.nodes {
    self.draw_node(canvas, run, index, node, paths.contains(index))
  }
  if run.party is [leader, ..] {
    let bob = @math.sin(self.frame.to_double() * 0.12).abs() * 5.0
    stand(
      canvas,
      idle_places[leader.kind],
      here.0 - 30.0,
      here.1 + 18.0 - bob,
      look={ ..plain, scale: 0.42, },
    )
  }
  page(canvas, 430.0, 58.0, 420.0, 76.0)
  canvas.text(
    640.0,
    70.0,
    "第\{run.floor + 1}階 \{@sim.floor_names[run.floor]}",
    size=2.0,
    align=Center,
    color=berry,
  )
  let text = match self.notice.text() {
    "" => "光っている行き先から1つ選びます"
    text => clip(text, 400.0)
  }
  canvas.text(640.0, 108.0, text, align=Center, color=bark)
  self.draw_company(canvas, run)
  draw_top(canvas, run)
  self.fx.draw(canvas)
  if @kit.spot_numbers(self.hover, "node_") is [index] &&
    index < run.nodes.length() {
    let node = run.nodes[index]
    let (x, y) = node_point(node)
    slip(canvas, x + 34.0, y - 20.0, node.place.name(), node.place.text())
  }
  explain_things(canvas, run, self.hover)
}

///|
fn Twentyfold::draw_node(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
  index : Int32,
  node : @sim.Node,
  open : Bool,
) -> Unit {
  let (x, y) = node_point(node)
  let boss = node.place == Boss
  let radius = if boss { 38.0 } else { 23.0 }
  let been = run.trail.contains(index)
  // Places the party has passed by are out of reach.
  let gone = run.at >= 0 && node.row <= run.nodes[run.at].row && !been
  let color = if gone { 0xa8967c } else { place_color(node.place) }
  let pulse = if open {
    @math.sin(self.frame.to_double() * 0.1) * 3.0 + 3.0
  } else {
    0.0
  }
  if open {
    canvas.circle(x, y, radius + 11.0 + pulse, honey, alpha=0.6)
    canvas.ring(x, y, radius + 11.0 + pulse, berry, width=3.0)
  }
  canvas.circle(x, y + 3.0, radius + 3.0, dark_wood, alpha=0.35)
  canvas.circle(x, y, radius + 3.0, dark_wood)
  canvas.circle(x, y, radius + 1.0, if open { honey } else { 0xe3cda0 })
  canvas.circle(x, y, radius - 2.0, color)
  let size = radius * 1.35
  icon(
    canvas,
    place_icon(node.place),
    x - size / 2.0,
    y - size / 2.0,
    size,
    alpha=if gone { 0.6 } else { 1.0 },
  )
  if been && index != run.at {
    canvas.circle(x + radius * 0.7, y + radius * 0.7, 8.0, leaf)
    let (left, top) = (x + radius * 0.7, y + radius * 0.7)
    canvas.line(left - 4.0, top, left - 1.0, top + 3.0, cream)
    canvas.line(left - 1.0, top + 3.0, left + 4.0, top - 3.0, cream)
  }
  canvas.area(
    "node_\{index}",
    x - radius - 8.0,
    y - radius - 8.0,
    radius * 2.0 + 16.0,
    radius * 2.0 + 16.0,
  )
  |> ignore
}

///|
/// The party and its relics, on the table below the map.
fn Twentyfold::draw_company(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
) -> Unit {
  plank(canvas, 0.0, 628.0, screen_w, 96.0, alpha=0.94)
  canvas.text(18.0, 640.0, "隊", color=cream)
  canvas.text(18.0, 662.0, "格 \{run.rank}", color=straw)
  canvas.text(18.0, 684.0, "\{run.wins}勝\{run.losses}敗", color=straw)
  for i, hero in run.party {
    let x = 116.0 + i.to_double() * 50.0
    canvas.rect(x, 642.0, 46.0, 58.0, tier_color(@sim.roster[hero.kind].tier))
    canvas.rect(x + 2.0, 644.0, 42.0, 54.0, 0xe9dcb8)
    bust(canvas, hero.kind, x + 2.0, 644.0, 42.0, 54.0)
    if hero.stars > 1 {
      stars(canvas, x + 23.0, 640.0, hero.stars, radius=5.0)
    }
  }
  for i, relic in run.relics {
    let x = 984.0 + (i % 7).to_double() * 40.0
    let y = 634.0 + (i / 7).to_double() * 42.0
    icon(canvas, relic_icon(relic), x, y, 36.0)
    canvas.area("relic_\{relic}", x, y, 40.0, 40.0) |> ignore
  }
  ignore(self)
}
