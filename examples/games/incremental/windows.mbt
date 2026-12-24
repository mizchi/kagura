///|
fn Workshop::step_window(self : Workshop, frame : @kit.Frame) -> Unit {
  let world = self.world
  match self.window {
    ChooseStyle =>
      match frame.click {
        "hands" => self.settle_style(Hands)
        "gears" => self.settle_style(Gears)
        _ => ()
      }
    ChooseLens =>
      match frame.click {
        "meteors" => self.settle_lens(Meteors)
        "harbor" => self.settle_lens(Harbor)
        _ => ()
      }
    Voyages => {
      for port in @sim.ports {
        if frame.click == port_id(port) && world.sail(port) {
          self.window = Closed
          self.keep()
          @kit.play(Start)
        }
      }
      if leaves(frame) {
        self.window = Closed
      }
    }
    Dawn =>
      if frame.click == "accept" {
        if world.dawn() {
          self.window = Closed
          self.keep()
          self.react()
        }
      } else if leaves(frame) {
        self.window = Closed
      }
    Menu =>
      if leaves(frame) {
        self.window = Closed
        self.sure = false
      } else if frame.click == "fresh" {
        self.start_over(@kit.host_seed() + world.ticks)
      }
    Closed => ()
  }
}

///|
fn leaves(frame : @kit.Frame) -> Bool {
  frame.click == "close" || frame.cancel
}

///|
fn Workshop::draw_voyages(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let (x, _) = @kit.window(
    canvas,
    800.0,
    428.0,
    "遠征の行き先",
    y=56.0,
    color=ui.violet,
    head=18.0,
  )
  canvas.text(
    480.0,
    114.0,
    "船は1隻です。戻るまで次の遠征には出せません。月の石は、夜明けのあとも残ります。",
    align=Center,
  )
  for i, port in @sim.ports {
    let key = @kit.Key::Char("123"[i].unsafe_to_char())
    draw_port(canvas, world, port, x + 20.0 + i.to_double() * 256.0, key)
  }
  canvas.text(
    480.0,
    382.0,
    "失敗すると: 星くず \{amount(world.salvage_dust())} と海図1枚。海図1枚で、全部の成功率がずっと \{@sim.chart_bonus} 上がります。",
    align=Center,
    color=ui.sky,
  )
  canvas.text(
    480.0,
    404.0,
    "いま 月の石 \{world.stones}個 / 海図 \{world.charts}枚",
    align=Center,
    color=ui.dim,
  )
  canvas.button("close", 390.0, 434.0, 180.0, 36.0, "もどる  [Esc]")
}

///|
/// One place to go: how long, how likely, and what for.
fn draw_port(
  canvas : @kit.Canvas,
  world : @sim.World,
  port : @sim.Port,
  x : Double,
  hotkey : @kit.Key,
) -> Unit {
  let (y, w) = (142.0, 248.0)
  let (left, right) = (x + 16.0, x + w - 16.0)
  canvas.button(port_id(port), x, y, w, 224.0, "", hotkey~)
  canvas.tile(port_icon(port), x + 14.0, y + 12.0, ui.violet, size=3.0)
  canvas.text(x + 74.0, y + 14.0, port_name(port), size=2.0)
  let time = seconds(world.voyage_ticks(port).to_double() / 60.0)
  canvas.text(left, y + 74.0, "かかる時間", color=ui.soft)
  canvas.text(right, y + 74.0, time, align=Right, color=ui.ink)
  let chance = world.chance(port)
  canvas.text(left, y + 98.0, "成功率", color=ui.soft)
  canvas.text(
    right,
    y + 98.0,
    "\{chance}%",
    align=Right,
    color=if chance >= 75 {
      ui.good
    } else if chance >= 45 {
      ui.gold
    } else {
      ui.orange
    },
  )
  let { stones, haul, .. } = port.course()
  let (prize, worth) = if stones > 0 {
    let percent = (@sim.stone_bonus * 100.0).round().to_int()
    ("月の石 \{stones}個", "全部の稼ぎ +\{stones * percent}%")
  } else {
    ("星くず \{amount(world.voyage_dust(port))}", "稼ぎの\{haul}秒分")
  }
  canvas.text(left, y + 130.0, "成功すると", color=ui.soft)
  canvas.text(right, y + 150.0, prize, align=Right, color=ui.gold)
  canvas.text(right, y + 170.0, worth, align=Right, color=ui.soft)
}

///|
fn Workshop::draw_dawn(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let more = world.new_seeds()
  let (x, _) = @kit.window(
    canvas,
    740.0,
    460.0,
    "夜明けを迎える",
    y=40.0,
    head=18.0,
  )
  canvas.text(
    480.0,
    94.0,
    "夜をやり直します。集めた量に応じて星の種をもらい、前より速く進めます。",
    align=Center,
  )
  let kept = kept_by_dawn(world)
  draw_list(
    canvas,
    x + 24.0,
    "残るもの",
    ui.good,
    @kit.mix(ui.panel, ui.good, 0.14),
    kept,
  )
  let lost = lost_by_dawn(world)
  draw_list(
    canvas,
    x + 378.0,
    "消えるもの",
    ui.bad,
    @kit.mix(ui.panel, ui.bad, 0.14),
    lost,
  )
  canvas.text(
    480.0,
    324.0,
    "全部の稼ぎ \{tenths(world.blessing())}倍 → \{tenths(world.blessing(more_seeds=more))}倍",
    size=2.0,
    align=Center,
    color=ui.gold,
  )
  let need = @sim.seeds_need(world.seeds + more + 1) - world.gathered
  let wait = match world.wait_for(world.dust + need) {
    Some(wait) => "(約\{seconds(wait)})"
    None => ""
  }
  canvas.text(
    480.0,
    368.0,
    "次の種まで、あと \{amount(need)}\{wait}",
    align=Center,
  )
  canvas.text(
    480.0,
    392.0,
    "種は、いちばん多く集めた夜の量で決まります。早くやり直しても得にはなりません。",
    align=Center,
    color=ui.dim,
  )
  canvas.button(
    "close",
    x + 60.0,
    432.0,
    270.0,
    46.0,
    "もう少し集める  [Esc]",
  )
  canvas.button(
    "accept",
    x + 410.0,
    432.0,
    270.0,
    46.0,
    "種 +\{more} で夜明けへ  [Enter]",
    hotkey=Enter,
    color=0x86482a,
  )
}

///|
fn kept_by_dawn(world : @sim.World) -> Array[String] {
  let kept = [
    "灯台 \{world.floor}段",
    "星の種 \{world.seeds} → \{world.seeds + world.new_seeds()}個",
    "月の石 \{world.stones}個",
    "海図 \{world.charts}枚",
  ]
  if world.voyage is Some(_) {
    kept.push("遠征中の船")
  }
  kept
}

///|
fn lost_by_dawn(world : @sim.World) -> Array[String] {
  let machines = @sim.goods
    .filter(good => good.is_machine() && world.count(good) > 0)
    .map(good => "\{good_name(good)}\{world.count(good)}")
    .join("、")
  [
    "星くず \{amount(world.dust)}",
    if machines == "" {
      "仕組み"
    } else {
      machines
    },
    "磨き布\{world.count(Cloth)}、網\{world.count(Net)}、笛\{world.count(Flute)}",
    "流儀とレンズの使い道(選び直せる)",
  ]
}

///|
/// What stays or what goes, in a box of its color.
fn draw_list(
  canvas : @kit.Canvas,
  x : Double,
  title : String,
  color : Int32,
  fill : Int32,
  lines : Array[String],
) -> Unit {
  let (y, w, h) = (128.0, 338.0, 178.0)
  canvas.rect(x, y, w, h, fill)
  canvas.frame(x, y, w, h, color, line=1.0)
  canvas.text(x + 16.0, y + 12.0, title, color~)
  for i, line in lines {
    canvas.text(x + 16.0, y + 40.0 + i.to_double() * 26.0, line)
  }
}

///|
fn Workshop::draw_menu(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let (x, _) = @kit.window(
    canvas,
    560.0,
    400.0,
    "休憩中",
    y=70.0,
    color=ui.sky,
    head=18.0,
  )
  for
    i, line in [
      "空をクリック: 網を投げる(押したままで投げ続ける)", "1〜7: 買う(押したままで続けて買う)",
      "T: 灯台を建てる   E: 遠征   R: 夜明け", "M: 音を消す / 出す",
    ] {
    canvas.text(x + 40.0, 130.0 + i.to_double() * 26.0, line)
  }
  canvas.text(
    480.0,
    250.0,
    "星の種 \{world.seeds}個 / 月の石 \{world.stones}個 / 海図 \{world.charts}枚",
    align=Center,
    color=ui.gold,
  )
  canvas.text(
    480.0,
    276.0,
    "進み具合は、このブラウザに自動で保存されます。",
    align=Center,
    color=ui.dim,
  )
  canvas.button(
    "close",
    x + 130.0,
    312.0,
    300.0,
    48.0,
    "つづける  [Enter]",
    hotkey=Enter,
    color=ui.go,
  )
  self.draw_start_over(canvas, x + 130.0, 384.0, 300.0, 40.0)
}

///|
/// The button that throws the stored night away, on the second press.
fn Workshop::draw_start_over(
  self : Workshop,
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  canvas.button(
    "fresh",
    x,
    y,
    w,
    h,
    if self.sure {
      "もう一度押すと、続きを消して始めます"
    } else {
      "最初から始める"
    },
    color=if self.sure { ui.stop } else { ui.button },
  )
}
