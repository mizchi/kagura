///|
/// The strip above the board: day, weather, money and how far the goal is.
fn Farm::draw_status(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  canvas.panel(board_x, 6.0, 720.0, 34.0)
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
  let short = (@sim.goal - world.money).max(0)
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
fn Farm::draw_side(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let x = 736.0
  let w = 216.0
  canvas.panel(x, 6.0, w, 528.0)
  let low = world.stamina < 20
  canvas.text(x + 12.0, 14.0, "体力", color=@kit.dim)
  canvas.text(
    x + w - 12.0,
    14.0,
    "\{world.stamina} / \{@sim.max_stamina}",
    align=Right,
    color=if low { @kit.bad } else { @kit.ink },
  )
  canvas.bar(
    x + 12.0,
    34.0,
    w - 24.0,
    8.0,
    world.stamina.to_double() / @sim.max_stamina.to_double(),
    if low {
      @kit.bad
    } else {
      @kit.good
    },
  )
  let left = @sim.day_end - world.minute
  canvas.text(x + 12.0, 52.0, "時刻 \{clock_text(world.minute)}")
  canvas.text(x + w - 12.0, 52.0, "夜8時まで", align=Right, color=@kit.dim)
  canvas.bar(
    x + 12.0,
    72.0,
    w - 24.0,
    8.0,
    left.to_double() / (@sim.day_end - @sim.day_start).to_double(),
    if left < 120 {
      @kit.orange
    } else {
      @kit.sky
    },
  )
  canvas.rect(x + 8.0, 90.0, w - 16.0, 1.0, @kit.panel_border)
  if world.floor > 0 {
    self.draw_cave_side(canvas, x, w)
  } else {
    self.draw_hands(canvas, x, w)
  }
  canvas.rect(x + 8.0, 338.0, w - 16.0, 1.0, @kit.panel_border)
  self.draw_basket(canvas, x, w)
  canvas.button(
    "home",
    x + 8.0,
    484.0,
    w - 16.0,
    42.0,
    "家に帰って寝る [Z]",
    hotkey=Char('Z'),
    color=0x4a4a86,
  )
  |> ignore
}

///|
/// Seeds and sprinklers: the one in hand is what an empty plot receives.
fn Farm::draw_hands(
  self : Farm,
  canvas : @kit.Canvas,
  x : Double,
  w : Double,
) -> Unit {
  let world = self.world
  canvas.text(x + 12.0, 98.0, "畑にまくもの", color=@kit.dim)
  for i, hand in self.hands() {
    let y = 118.0 + i.to_double() * 36.0
    let count = match hand {
      Seed(crop) => world.seed_count(crop)
      SprinklerInHand => world.sprinklers
    }
    canvas.button(
      hand_id(hand),
      x + 8.0,
      y,
      w - 16.0,
      32.0,
      "",
      selected=self.hand == hand,
      hotkey=Char("123456"[i].unsafe_to_char()),
      color=0x2c3b4f,
    )
    |> ignore
    let expired = hand is Seed(crop) && !crop.finishes(world.day)
    let color = if count == 0 {
      0xa9b4ca
    } else if expired {
      @kit.bad
    } else {
      @kit.ink
    }
    match hand {
      Seed(crop) => {
        draw_produce(canvas, crop, x + 28.0, y + 14.0)
        canvas.text(x + 50.0, y + 8.0, crop_name(crop), color~)
      }
      SprinklerInHand => {
        draw_sprinkler(canvas, x + 28.0, y + 17.0)
        canvas.text(x + 50.0, y + 8.0, "散水機", color~)
      }
    }
    canvas.text(x + w - 18.0, y + 8.0, "×\{count}", align=Right, color~)
  }
}

///|
/// What was gathered, and what tomorrow brings.
fn Farm::draw_basket(
  self : Farm,
  canvas : @kit.Canvas,
  x : Double,
  w : Double,
) -> Unit {
  let world = self.world
  canvas.text(x + 12.0, 346.0, "かご", color=@kit.dim)
  canvas.text(
    x + w - 12.0,
    346.0,
    "\{world.basket_value()}コイン分",
    align=Right,
    color=@kit.gold,
  )
  let mut slot = 0
  for good in @sim.goods {
    let count = world.good_count(good)
    if count > 0 && slot < 8 {
      let left = x + 8.0 + (slot % 4).to_double() * 50.0
      let top = 366.0 + (slot / 4).to_double() * 34.0
      draw_good(canvas, good, left, top)
      canvas.text(left + 32.0, top + 9.0, "\{count}")
      slot += 1
    }
  }
  if slot == 0 {
    canvas.text(x + 12.0, 374.0, "まだ何もありません", color=@kit.dim)
  }
  let value = world.field_value()
  canvas.text(x + 12.0, 440.0, "畑で育つ分", color=@kit.dim)
  canvas.text(
    x + w - 12.0,
    440.0,
    "\{value}コイン分",
    align=Right,
    color=if value > 0 { @kit.good } else { @kit.dim },
  )
  let soon = world.count_plots(plot => {
    plot.crop is Some(_) && plot.nights_left() == 1
  })
  canvas.text(x + 12.0, 460.0, "明日採れる株", color=@kit.dim)
  canvas.text(x + w - 12.0, 460.0, "\{soon}", align=Right)
}
