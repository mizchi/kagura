///|
/// The strip above the board: day, weather, money and how far the goal is.
fn Farm::draw_status(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  canvas.panel(board.x, 6.0, 720.0, 34.0)
  canvas.text(
    20.0,
    15.0,
    "\{world.day}日目 / \{@sim.last_day}",
    color=@kit.gold,
  )
  canvas.text(
    124.0,
    15.0,
    "今日 \{weather_name(world.raining())}",
    color=if world.raining() { @kit.sky } else { @kit.ink },
  )
  if world.day < @sim.last_day {
    let rain = world.rain[world.day + 1]
    canvas.text(
      210.0,
      15.0,
      "明日 \{weather_name(rain)}",
      color=if rain { @kit.sky } else { @kit.dim },
    )
  }
  canvas.tile((41, 4), 304.0, 7.0, @kit.gold)
  canvas.text(342.0, 15.0, "\{world.money} コイン", color=@kit.gold)
  let goal = @sim.goal.to_double()
  let owned = (world.money.to_double() / goal).min(1.0)
  canvas.bar(456.0, 31.0, 264.0, 5.0, owned, @kit.gold)
  // In a darker shade, what is already picked or growing: an empty purse with
  // a full field is not a loss.
  let growing = (world.basket_value() + world.field_value()).to_double() / goal
  canvas.rect(
    456.0 + 264.0 * owned,
    31.0,
    264.0 * growing.min(1.0 - owned),
    5.0,
    0x5f9a63,
  )
  let short = @sim.goal - world.money
  canvas.text(
    720.0,
    12.0,
    if short > 0 {
      "目標 \{@sim.goal} まで あと \{short}"
    } else {
      "目標に届きました。家で寝ましょう"
    },
    align=Right,
    color=if short > 0 { @kit.ink } else { @kit.good },
  )
}

///|
/// Left edge and width of the side panel.
let side_x : Double = 736.0

///|
let side_w : Double = 216.0

///|
/// One line of the side panel: a name on the left, its value on the right.
fn draw_entry(
  canvas : @kit.Canvas,
  y : Double,
  name : String,
  value : String,
  color : Int32,
) -> Unit {
  canvas.text(side_x + 12.0, y, name, color=@kit.dim)
  canvas.text(side_x + side_w - 12.0, y, value, align=Right, color~)
}

///|
fn Farm::draw_side(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  canvas.panel(side_x, 6.0, side_w, 528.0)
  fn gauge(y : Double, left : Int32, all : Int32, color : Int32) {
    let part = left.to_double() / all.to_double()
    canvas.bar(side_x + 12.0, y, side_w - 24.0, 8.0, part, color)
  }

  fn rule(y : Double) {
    canvas.rect(side_x + 8.0, y, side_w - 16.0, 1.0, @kit.panel_border)
  }

  let (ink, fill) = if world.stamina < 20 {
    (@kit.bad, @kit.bad)
  } else {
    (@kit.ink, @kit.good)
  }
  let strength = "\{world.stamina} / \{@sim.max_stamina}"
  draw_entry(canvas, 14.0, "体力", strength, ink)
  gauge(34.0, world.stamina, @sim.max_stamina, fill)
  canvas.text(side_x + 12.0, 52.0, "時刻 \{@kit.clock(world.minute)}")
  let right = side_x + side_w - 12.0
  canvas.text(right, 52.0, "夜8時まで", align=Right, color=@kit.dim)
  let left = @sim.day_end - world.minute
  let fill = if left < 120 { @kit.orange } else { @kit.sky }
  gauge(72.0, left, @sim.day_end - @sim.day_start, fill)
  rule(90.0)
  match world.cave() {
    Some(cave) => self.draw_cave_side(canvas, cave)
    None => self.draw_hands(canvas)
  }
  rule(338.0)
  self.draw_basket(canvas)
  self.draw_prospects(canvas)
  canvas.button(
    "home",
    side_x + 8.0,
    484.0,
    side_w - 16.0,
    42.0,
    "家に帰って寝る [Z]",
    hotkey=Char('Z'),
    color=0x4a4a86,
  )
}

///|
/// Seeds and sprinklers: the one in hand is what an empty plot receives.
fn Farm::draw_hands(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  canvas.text(side_x + 12.0, 98.0, "畑にまくもの", color=@kit.dim)
  for i, hand in self.hands() {
    let y = 118.0 + i.to_double() * 36.0
    canvas.button(
      hand_id(hand),
      side_x + 8.0,
      y,
      side_w - 16.0,
      32.0,
      "",
      selected=self.hand == hand,
      hotkey=Char("123456"[i].unsafe_to_char()),
      color=0x2c3b4f,
    )
    let (name, count) = match hand {
      Seed(crop) => (crop_name(crop), world.seed_count(crop))
      SprinklerInHand => ("散水機", world.sprinklers)
    }
    let color = if count == 0 {
      0xa9b4ca
    } else if hand is Seed(crop) && !crop.finishes(world.day) {
      @kit.bad
    } else {
      @kit.ink
    }
    match hand {
      Seed(crop) => draw_produce(canvas, crop, side_x + 28.0, y + 14.0)
      SprinklerInHand => draw_sprinkler(canvas, side_x + 28.0, y + 17.0)
    }
    canvas.text(side_x + 50.0, y + 8.0, name, color~)
    let right = side_x + side_w - 18.0
    canvas.text(right, y + 8.0, "×\{count}", align=Right, color~)
  }
}

///|
/// What was gathered.
fn Farm::draw_basket(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let worth = "\{world.basket_value()}コイン分"
  draw_entry(canvas, 346.0, "かご", worth, @kit.gold)
  let held = @sim.goods.filter(good => world.good_count(good) > 0)
  if held.is_empty() {
    canvas.text(
      side_x + 12.0,
      374.0,
      "まだ何もありません",
      color=@kit.dim,
    )
  }
  for slot, good in held {
    // Two rows of four are all there is room for.
    if slot < 8 {
      let left = side_x + 8.0 + (slot % 4).to_double() * 50.0
      let top = 366.0 + (slot / 4).to_double() * 34.0
      draw_good(canvas, good, left, top)
      canvas.text(left + 32.0, top + 9.0, "\{world.good_count(good)}")
    }
  }
}

///|
/// What still stands in the field.
fn Farm::draw_prospects(self : Farm, canvas : @kit.Canvas) -> Unit {
  let value = self.world.field_value()
  let color = if value > 0 { @kit.good } else { @kit.dim }
  draw_entry(canvas, 440.0, "畑で育つ分", "\{value}コイン分", color)
  let soon = self.world.count_plots(plot => {
    plot.crop is Some(_) && plot.nights_left() == 1
  })
  draw_entry(canvas, 460.0, "明日採れる株", "\{soon}", @kit.ink)
}
