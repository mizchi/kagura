///|
impl @kit.Game for Workshop with fn draw(self, canvas) {
  canvas.rect(0.0, 0.0, 960.0, 540.0, @kit.night)
  self.fx.shaken(canvas, () => {
    canvas.shifted(scene_x, scene_y, () => self.draw_scene(canvas))
  })
  let on_sky = canvas.area(
    "sky",
    scene_x,
    scene_y,
    @sim.sky_width,
    horizon,
    enabled=self.screen == Play,
  )
  self.fx.draw(canvas)
  if on_sky &&
    self.screen == Play &&
    self.window == Closed &&
    !self.world.done() {
    self.draw_net(canvas)
  }
  // The scene, the net and rising numbers stop at the edge of the window.
  canvas.rect(0.0, 0.0, 960.0, scene_y, @kit.night)
  canvas.rect(0.0, scene_y, scene_x, scene_h, @kit.night)
  canvas.rect(0.0, scene_y + scene_h, 960.0, 540.0, @kit.night)
  canvas.rect(scene_x + @sim.sky_width, scene_y, 960.0, scene_h, @kit.night)
  self.draw_flying(canvas)
  self.draw_status(canvas)
  self.draw_chain(canvas)
  let pointed = self.draw_side(canvas)
  let urgent = self.notice_ticks > 0
  @kit.hint_bar(
    canvas,
    scene_x,
    484.0,
    @sim.sky_width,
    50.0,
    if urgent {
      self.notice
    } else {
      self.hint()
    },
    color=if urgent { @kit.orange } else { @kit.sky },
  )
  match self.screen {
    Title => self.draw_title(canvas)
    Over =>
      @kit.result_card(
        canvas,
        won=true,
        title="灯台が完成した",
        lines=self.review(),
      )
    Play =>
      match self.window {
        Closed =>
          if pointed is Some((good, y)) {
            self.draw_tip(canvas, good, y)
          }
        ChooseStyle => self.draw_style_choice(canvas)
        ChooseLens => self.draw_lens_choice(canvas)
        Voyages => self.draw_voyages(canvas)
        Dawn => self.draw_dawn(canvas)
        Menu => self.draw_menu(canvas)
      }
  }
}

///|
fn Workshop::draw_title(self : Workshop, canvas : @kit.Canvas) -> Unit {
  @kit.title_card(
    canvas,
    title="星くず工房",
    goal="星くずを集めて、7段の灯台に火をともすゲームです。10〜15分ほどで終わり、負けはありません。",
    steps=[
      {
        icon: (2, 15),
        color: 0x9be0a4,
        text: "空をクリックして網を投げる。円に入った星くずを全部取ります。まとめて取るほど、1個の値打ちが上がります。",
      },
      {
        icon: good_icon(Helper),
        color: good_color(Helper),
        text: "たまった星くずで見習いや気球を買う。手を止めていても集まるようになります。",
      },
      {
        icon: (43, 20),
        color: @kit.gold,
        text: "灯台を1段ずつ建てる。建てるたびに、できることが増えます。",
      },
    ],
    controls="マウスかタッチ  /  1〜7 買う   T 灯台   E 遠征   R 夜明け   M 消音",
    start=if self.saved is Some(_) { "つづきから" } else { "はじめる" },
  )
  if self.saved is Some(world) {
    canvas.button(
      "fresh",
      340.0,
      494.0,
      280.0,
      34.0,
      if self.sure {
        "もう一度押すと、続きを消して始めます"
      } else {
        "最初から始める"
      },
      color=if self.sure { 0x8a3a3a } else { @kit.button_fill },
    )
    |> ignore
    canvas.text(
      480.0,
      468.0,
      "つづき: \{world.night}回目の夜  灯台 \{world.floor}/7段  \{clock(world.ticks)}",
      align=Center,
      color=@kit.dim,
    )
  } else if self.record > 0 {
    canvas.text(
      480.0,
      506.0,
      "最短の記録 \{ticks_text(self.record)}",
      align=Center,
      color=@kit.gold,
    )
  }
}

///|
fn Workshop::draw_flying(self : Workshop, canvas : @kit.Canvas) -> Unit {
  for star in self.flying {
    let part = star.age.to_double() / 24.0
    let ease = part * part
    small_star(
      canvas,
      star.x + (24.0 - star.x) * ease,
      star.y + (22.0 - star.y) * ease,
      7.0,
      star.color,
    )
  }
}

///|
fn Workshop::draw_status(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  small_star(canvas, 24.0, 22.0, 14.0, star_white)
  canvas.text(44.0, 6.0, amount(world.dust), size=2.0, color=@kit.gold)
  let speed = if world.rush > 0 { 2.0 } else { 1.0 }
  canvas.text(
    196.0,
    5.0,
    "仕組み 毎秒 +\{rate(world.machine_rate() * speed)}",
    color=if world.rush > 0 { @kit.orange } else { @kit.ink },
  )
  if world.rush > 0 {
    canvas.text(372.0, 5.0, "2倍速", color=@kit.orange)
  }
  canvas.text(
    196.0,
    23.0,
    "網     毎秒 +\{rate(world.hand_rate)}",
    color=@kit.dim,
  )
  canvas.text(552.0, 5.0, "\{world.night}回目の夜", align=Right)
  let faster = match world.pace_ratio() {
    Some(ratio) if ratio >= 1.05 => "前の夜の\{rate(ratio)}倍  "
    _ => ""
  }
  canvas.text(
    552.0,
    23.0,
    faster + clock(world.ticks),
    align=Right,
    color=if faster == "" { @kit.dim } else { @kit.good },
  )
  canvas.button(
    "menu",
    562.0,
    6.0,
    62.0,
    30.0,
    "休む",
    enabled=self.screen == Play,
  )
  |> ignore
}

///|
/// The chain of good catches, in the corner of the sky.
fn Workshop::draw_chain(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  if world.chain == 0 {
    return
  }
  let (x, y) = (16.0, 52.0)
  canvas.rect(x, y, 176.0, 24.0, @kit.night, alpha=0.6)
  canvas.text(
    x + 6.0,
    y + 4.0,
    "連続 \{world.chain}  値打ち\{tenths(@sim.chain_bonus(world.chain))}倍",
    color=@kit.gold,
  )
}
