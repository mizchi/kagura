///|
let side_x : Double = 632.0

///|
let side_w : Double = 320.0

///|
/// The counter. Returns the good under the pointer and the top of its row.
fn Workshop::draw_side(
  self : Workshop,
  canvas : @kit.Canvas,
) -> (@sim.Good, Double)? {
  canvas.panel(side_x, 6.0, side_w, 528.0)
  self.draw_floor(canvas)
  let mut pointed : (@sim.Good, Double)? = None
  let mut y = 104.0
  let mut teased = false
  for i, good in @sim.goods {
    if self.world.unlocked(good) {
      if self.draw_good(canvas, good, i, y) {
        pointed = Some((good, y))
      }
      y += 45.0
    } else if !teased && good.is_machine() {
      teased = true
      canvas.rect(side_x + 8.0, y, side_w - 16.0, 40.0, 0x161c2c)
      canvas.tile((0, 10), side_x + 22.0, y + 4.0, 0x4a5678)
      canvas.text(side_x + 62.0, y + 12.0, locked_reason(good), color=@kit.dim)
      y += 45.0
    }
  }
  if self.world.has_ship() && !self.world.done() {
    self.draw_ship_card(canvas)
  }
  if self.world.can_dawn() {
    self.draw_dawn_card(canvas)
  }
  pointed
}

///|
fn locked_reason(good : @sim.Good) -> String {
  match good {
    Balloon => "土台を建てると「気球」"
    Skiff => "石積みと気球5台で「飛び船」"
    _ => "2回目の夜に「天の水車」"
  }
}

///|
fn Workshop::draw_floor(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let (x, y, w) = (side_x + 8.0, 14.0, side_w - 16.0)
  if world.done() {
    canvas.text(
      x + w / 2.0,
      y + 30.0,
      "灯台が完成しました",
      align=Center,
      color=@kit.gold,
    )
    return
  }
  let next = world.floor + 1
  let cost = @sim.floors[world.floor]
  let ready = world.floor_problem() == ""
  let blink = ready && canvas.tick / 20 % 2 == 0
  canvas.button(
    "floor",
    x,
    y,
    w,
    78.0,
    "",
    enabled=ready,
    selected=blink,
    color=0x7a6426,
  )
  canvas.tile(
    (43, 20),
    x + 8.0,
    y + 8.0,
    if ready {
      @kit.gold
    } else {
      0x9fa9c4
    },
  )
  canvas.text(
    x + 48.0,
    y + 8.0,
    "灯台 \{world.floor}/7  次は\{floor_name(next)}",
  )
  canvas.text(
    x + 48.0,
    y + 28.0,
    floor_promise(next),
    color=if ready { @kit.ink } else { 0xb7c1dc },
  )
  canvas.bar(x + 10.0, y + 50.0, w - 20.0, 20.0, world.dust / cost, 0x8a7430)
  canvas.text(x + 16.0, y + 52.0, floor_state(world))
  canvas.text(
    x + w - 16.0,
    y + 52.0,
    amount(cost),
    align=Right,
    color=@kit.gold,
  )
}

///|
/// Whether the next part can be built, or how long it takes until then.
fn floor_state(world : @sim.World) -> String {
  if world.needs_dawn() {
    "先に夜明けが必要"
  } else if world.floor_problem() == "" {
    "建てる [T]"
  } else {
    match world.wait_for(@sim.floors[world.floor]) {
      Some(wait) if wait < 600.0 => "あと \{seconds(wait)}"
      _ => "まだ遠い"
    }
  }
}

///|
/// One line of the counter. Returns whether the pointer is on it.
fn Workshop::draw_good(
  self : Workshop,
  canvas : @kit.Canvas,
  good : @sim.Good,
  index : Int32,
  y : Double,
) -> Bool {
  let world = self.world
  let x = side_x + 8.0
  let w = side_w - 16.0
  let count = world.count(good)
  let open = world.buy_problem(good) == ""
  canvas.button(buy_id(good), x, y, w, 40.0, "", enabled=open)
  let hovered = canvas.points_at(buy_id(good))
  canvas.text(x + 4.0, y + 12.0, "\{index + 1}", color=@kit.dim)
  draw_good_icon(canvas, good, x + 31.0, y + 20.0, open || count > 0)
  let name = if good.is_machine() || good == Cloth {
    "\{good_name(good)} \{count}"
  } else {
    "\{good_name(good)} \{count}/\{good.limit()}"
  }
  canvas.text(x + 52.0, y + 3.0, name)
  if good.is_machine() {
    // Filled toward the next doubling.
    for i in 0..<@sim.milestone {
      canvas.rect(
        x + 158.0 + i.to_double() * 9.0,
        y + 7.0,
        7.0,
        7.0,
        if i < count % @sim.milestone {
          @kit.gold
        } else {
          0x46527a
        },
      )
    }
  }
  canvas.text(
    x + 52.0,
    y + 21.0,
    self.effect(good),
    color=if open { 0xd5def5 } else { @kit.dim },
  )
  draw_price(canvas, world, good, x + w - 8.0, y)
  hovered
}

///|
/// The price, and how long until it can be paid.
fn draw_price(
  canvas : @kit.Canvas,
  world : @sim.World,
  good : @sim.Good,
  right : Double,
  y : Double,
) -> Unit {
  if world.count(good) >= good.limit() {
    canvas.text(right, y + 12.0, "最大", align=Right, color=@kit.gold)
    return
  }
  let cost = world.cost(good)
  let open = world.buy_problem(good) == ""
  canvas.text(
    right,
    y + 3.0,
    amount(cost),
    align=Right,
    color=if open { @kit.gold } else { 0xc9b98a },
  )
  let (state, tone) = if open {
    ("買える", @kit.good)
  } else {
    match world.wait_for(cost) {
      Some(wait) => (seconds(wait), @kit.dim)
      None => ("", @kit.dim)
    }
  }
  canvas.text(right, y + 21.0, state, align=Right, color=tone)
}

///|
/// Flying things look the same here as in the sky.
fn draw_good_icon(
  canvas : @kit.Canvas,
  good : @sim.Good,
  x : Double,
  y : Double,
  bright : Bool,
) -> Unit {
  match good {
    Balloon => draw_balloon(canvas, x, y - 6.0, 0xe8705f, 0.75)
    Skiff => draw_boat(canvas, x, y + 6.0, 1.0, 0x4f86b8, 0xe6f4ff, 0.8)
    _ => {
      let color = good_color(good)
      canvas.tile(
        good_icon(good),
        x - 16.0,
        y - 16.0,
        if bright {
          color
        } else {
          @kit.mix(color, @kit.panel_fill, 0.4)
        },
      )
    }
  }
}

///|
/// What one more of it changes.
fn Workshop::effect(self : Workshop, good : @sim.Good) -> String {
  let world = self.world
  match good {
    Cloth => {
      let now = world.star_value()
      "1個 \{rate(now)}→\{rate(now * @sim.cloth_bonus)}"
    }
    Net => "円が広がる"
    Flute => "空の星が1.2倍"
    _ => "毎秒 +\{rate(world.gain(good))}"
  }
}

///|
/// What the pointed good does and how soon it pays itself back.
fn Workshop::draw_tip(
  self : Workshop,
  canvas : @kit.Canvas,
  good : @sim.Good,
  y : Double,
) -> Unit {
  let world = self.world
  let about = match good {
    Helper => "地面に落ちた星くずを運びます。"
    Balloon => "空で星くずを集めて持ち帰ります。"
    Skiff => "雲の上まで飛び、一度にたくさん運びます。"
    Mill => "天の川の星くずを汲み上げます。"
    Cloth => "網で取る1個の値打ちが上がります。"
    Net => "網の円が広がり、一度に多く取れます。"
    Flute =>
      "空を流れる星が増えます。3個分の青い星も混じりやすくなります。"
  }
  let twice = if good.is_machine() {
    "\{@sim.milestone}\{counter(good)}そろうごとに、働きが2倍になります。"
  } else {
    ""
  }
  let gain = world.gain(good)
  let back = if world.count(good) >= good.limit() {
    ""
  } else if gain <= 0.0 {
    "網を投げると、元が取れる時間を計れます。"
  } else {
    "買うと約\{seconds(world.cost(good) / gain)}で元が取れます。"
  }
  @kit.tooltip(
    canvas,
    side_x - 306.0,
    y - 10.0,
    good_name(good),
    [about, twice, back].filter(line => line != "").join("\n"),
    color=good_color(good),
    width=300.0,
  )
}

///|
fn Workshop::draw_ship_card(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let (x, y, w) = (side_x + 8.0, 422.0, side_w - 16.0)
  match world.voyage {
    None => {
      canvas.button(
        "voyage",
        x,
        y,
        w,
        48.0,
        "",
        hotkey=Char('E'),
        color=0x6b4a86,
      )
      draw_boat(canvas, x + 30.0, y + 30.0, 1.0, 0xb5773f, 0xffe08a, 0.8)
      canvas.text(x + 60.0, y + 6.0, "遠征に出す [E]")
      canvas.text(
        x + 60.0,
        y + 26.0,
        "船が港で待っています",
        color=0xe2d2f5,
      )
    }
    Some(voyage) => {
      canvas.rect(x, y, w, 48.0, 0x231c33)
      canvas.frame(x, y, w, 48.0, 0x5b4a78, line=1.0)
      canvas.tile(port_icon(voyage.port), x + 8.0, y + 8.0, @kit.violet)
      canvas.text(x + 48.0, y + 5.0, "\{port_name(voyage.port)}へ遠征中")
      canvas.text(
        x + w - 8.0,
        y + 5.0,
        "成功 \{world.chance(voyage.port)}%",
        align=Right,
        color=@kit.violet,
      )
      let gone = 1.0 - voyage.left.to_double() / voyage.total.to_double()
      canvas.bar(x + 48.0, y + 28.0, 180.0, 12.0, gone, @kit.violet)
      canvas.text(
        x + w - 8.0,
        y + 26.0,
        seconds(voyage.left.to_double() / 60.0),
        align=Right,
        color=@kit.dim,
      )
    }
  }
}

///|
fn Workshop::draw_dawn_card(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let (x, y, w) = (side_x + 8.0, 478.0, side_w - 16.0)
  let more = world.new_seeds()
  let open = more > 0
  canvas.button(
    "dawn",
    x,
    y,
    w,
    46.0,
    "",
    enabled=open,
    selected=world.needs_dawn() && canvas.tick / 20 % 2 == 0,
    hotkey=Char('R'),
    color=0x9a5a34,
  )
  canvas.tile(
    (29, 12),
    x + 8.0,
    y + 7.0,
    if open {
      @kit.gold
    } else {
      @kit.dim
    },
  )
  canvas.text(
    x + 48.0,
    y + 5.0,
    "夜明け [R]",
    color=if open { @kit.ink } else { @kit.dim },
  )
  canvas.text(
    x + w - 8.0,
    y + 5.0,
    "種 +\{more}",
    align=Right,
    color=if open { @kit.gold } else { @kit.dim },
  )
  let line = if open {
    "全部の稼ぎ \{tenths(world.blessing())}→\{tenths(world.blessing(more_seeds=more))}倍"
  } else {
    "前の夜を超えると種が増える"
  }
  canvas.text(
    x + 48.0,
    y + 25.0,
    line,
    color=if open { 0xffe3c4 } else { @kit.dim },
  )
}
