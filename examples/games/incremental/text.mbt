///|
fn buy_id(good : @sim.Good) -> String {
  "buy_\{good.index() + 1}"
}

///|
fn port_id(port : @sim.Port) -> String {
  "port_\{port.index() + 1}"
}

///|
fn good_name(good : @sim.Good) -> String {
  match good {
    Helper => "見習い"
    Balloon => "気球"
    Skiff => "飛び船"
    Mill => "天の水車"
    Cloth => "磨き布"
    Net => "大きな網"
    Flute => "星呼びの笛"
  }
}

///|
fn counter(good : @sim.Good) -> String {
  if good == Helper {
    "人"
  } else {
    "台"
  }
}

///|
/// Balloons and boats are drawn as shapes, so they have no tile of their own.
fn good_icon(good : @sim.Good) -> (Int32, Int32) {
  match good {
    Helper => (25, 4)
    Cloth => (47, 8)
    Net => (2, 15)
    Flute => (39, 16)
    _ => (37, 2)
  }
}

///|
fn good_color(good : @sim.Good) -> Int32 {
  match good {
    Helper => 0xffd9a0
    Balloon => 0xff9d8a
    Skiff => 0x9fe3ff
    Mill => 0xc79bff
    Cloth => 0xf4f1e4
    Net => 0x9be0a4
    Flute => 0xffe08a
  }
}

///|
/// What it is for, in one sentence, when it first appears.
fn good_news(good : @sim.Good) -> String {
  match good {
    Helper =>
      "見習いは、地面に落ちた星くずを拾って運びます。"
    Balloon =>
      "気球は空で星くずを集め、見習いの8倍を持ち帰ります。"
    Skiff =>
      "「飛び船」が作れるようになりました。気球の11倍を運びます。"
    Mill =>
      "「天の水車」が作れるようになりました。天の川の星くずを、休まず汲み上げます。"
    Cloth =>
      "「磨き布」が買えるようになりました。網で取る星くずの値打ちが上がります。"
    Net =>
      "「大きな網」が買えるようになりました。円が広がり、一度に多く取れます。"
    Flute =>
      "「星呼びの笛」が買えるようになりました。空の星が増え、3個分の青い星も混じります。"
  }
}

///|
fn floor_name(floor : Int32) -> String {
  match floor {
    1 => "土台"
    2 => "石積み"
    3 => "船着き場"
    4 => "見晴らし台"
    5 => "レンズ"
    6 => "灯室"
    _ => "灯火"
  }
}

///|
/// What building it brings, for the button.
fn floor_promise(floor : Int32) -> String {
  match floor {
    1 => "気球を作れるようになる"
    2 => "工房の流儀を選べる"
    3 => "遠征に出られるようになる"
    4 => "夜明けを迎えられる"
    5 => "レンズの使い道を選べる"
    6 => "全部の稼ぎが\{tenths(@sim.lamp_bonus)}倍"
    _ => "火をともして完成"
  }
}

///|
fn floor_news(floor : Int32) -> String {
  match floor {
    1 => "気球が作れるようになりました。" + good_news(Balloon)
    2 => "石積みができました。工房の流儀を選びます。"
    3 =>
      "船着き場ができました。「遠征」で船を出すと、時間はかかりますが大きな土産があります。"
    4 =>
      "見晴らし台ができました。「夜明け」を迎えると、稼ぎを増やす種をもらって夜をやり直せます。"
    5 => "レンズができました。使い道を選びます。"
    6 =>
      "灯室ができました。全部の稼ぎが\{tenths(@sim.lamp_bonus)}倍です。残りは灯火だけです。"
    _ => "灯台に火がともりました。"
  }
}

///|
fn port_name(port : @sim.Port) -> String {
  match port {
    Cloud => "近くの雲"
    Moon => "月"
    Comet => "ほうき星"
  }
}

///|
fn port_icon(port : @sim.Port) -> (Int32, Int32) {
  match port {
    Cloud => (5, 2)
    Moon => (20, 5)
    Comet => (29, 11)
  }
}

///|
fn voyage_news(
  world : @sim.World,
  voyage : @sim.Voyage,
  haul : @sim.Haul,
) -> String {
  let name = port_name(voyage.port)
  if !haul.success {
    "「\{name}」には着けませんでした。海図が増え、これからの成功率が\{@sim.chart_bonus}上がります。星くず \{amount(haul.dust)} は持ち帰りました。"
  } else if haul.stones > 0 {
    "「\{name}」から月の石を\{haul.stones}個持ち帰りました。全部の稼ぎが\{tenths(world.blessing())}倍になっています。"
  } else {
    "「\{name}」から星くず \{amount(haul.dust)} を持ち帰りました。"
  }
}

///|
/// Stardust in at most three digits and a Japanese unit.
fn amount(value : Double) -> String {
  if value < 10000.0 {
    return value.floor().to_int().to_string()
  }
  let (unit, name) = if value < 1.0e8 {
    (1.0e4, "万")
  } else if value < 1.0e12 {
    (1.0e8, "億")
  } else {
    (1.0e12, "兆")
  }
  let head = value / unit
  if head < 10.0 {
    let n = (head * 100.0).floor().to_int()
    "\{n / 100}.\{n / 10 % 10}\{n % 10}\{name}"
  } else if head < 100.0 {
    tenths_down(head) + name
  } else {
    "\{head.floor().to_int()}\{name}"
  }
}

///|
/// Per second: small rates need a decimal.
fn rate(value : Double) -> String {
  if value < 100.0 {
    tenths(value)
  } else {
    amount(value)
  }
}

///|
fn tenths(value : Double) -> String {
  tenths_down(value + 0.05)
}

///|
fn tenths_down(value : Double) -> String {
  let n = (value * 10.0).floor().to_int()
  "\{n / 10}.\{n % 10}"
}

///|
fn seconds(value : Double) -> String {
  let whole = value.ceil().to_int()
  if whole < 60 {
    "\{whole}秒"
  } else if whole < 3600 {
    "\{whole / 60}分\{whole % 60}秒"
  } else {
    "1時間以上"
  }
}

///|
fn ticks_text(ticks : Int32) -> String {
  "\{ticks / 3600}分\{ticks / 60 % 60}秒"
}

///|
fn clock(ticks : Int32) -> String {
  let left = ticks / 60 % 60
  "\{ticks / 3600}:\{if left < 10 { "0" } else { "" }}\{left}"
}
