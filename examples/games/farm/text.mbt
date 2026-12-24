///|
fn crop_name(crop : @sim.Crop) -> String {
  match crop {
    Radish => "ラディッシュ"
    Turnip => "カブ"
    Potato => "ジャガイモ"
    Strawberry => "イチゴ"
    Pumpkin => "カボチャ"
  }
}

///|
fn good_name(good : @sim.Good) -> String {
  match good {
    Produce(crop) => crop_name(crop)
    Egg => "卵"
    Grass => "野草"
    Crystal => "水晶"
    Gold => "金"
    Copper => "銅"
  }
}

///|
fn ware_name(ware : @sim.Ware) -> String {
  match ware {
    Sprinkler => "散水機"
    WateringCan => "軽いじょうろ"
    Pickaxe => "鋼のつるはし"
    Coop => "鶏小屋の修理"
    Hen => "鶏"
  }
}

///|
/// What a ware is for, with what it would be worth from today.
fn ware_note(world : @sim.World, ware : @sim.Ware) -> String {
  let left = @sim.last_day - world.day
  match ware {
    Sprinkler =>
      "まわり8マスに毎朝水をまく。1日に最大で体力\{8 * world.water_cost()}が浮く。"
    WateringCan =>
      "水やり1回の体力が4から3に減る。今の畑なら1日に体力\{world.hand_watered()}が浮く。"
    Pickaxe =>
      "岩を1つ砕く体力が2減る。鉱山へ通うなら早いほど得。"
    Coop =>
      "鶏を\{@sim.max_hens}羽まで飼えるようになる。鶏は別に買う。"
    Hen => {
      let outlook = world.hen_outlook()
      if outlook > 0 {
        "毎朝 卵1個(\{@sim.Good::Egg.price()})。餌は野草1つ。残り\{left}日で1羽 +\{outlook} の見込み。"
      } else {
        "残り\{left}日では、代金を取り戻せません。"
      }
    }
  }
}

///|
fn hand_id(hand : @sim.Hand) -> String {
  match hand {
    Seed(Radish) => "hand_radish"
    Seed(Turnip) => "hand_turnip"
    Seed(Potato) => "hand_potato"
    Seed(Strawberry) => "hand_strawberry"
    Seed(Pumpkin) => "hand_pumpkin"
    SprinklerInHand => "hand_sprinkler"
  }
}

///|
fn buy_id(crop : @sim.Crop, count : Int32) -> String {
  "buy_\{hand_id(Seed(crop))[5:]}_\{count}"
}

///|
fn ware_id(ware : @sim.Ware) -> String {
  match ware {
    Sprinkler => "buy_sprinkler"
    WateringCan => "buy_can"
    Pickaxe => "buy_pickaxe"
    Coop => "buy_coop"
    Hen => "buy_hen"
  }
}

///|
/// What can be held today: seeds the shop has begun to sell, then sprinklers.
fn Farm::hands(self : Farm) -> Array[@sim.Hand] {
  let world = self.world
  let hands : Array[@sim.Hand] = []
  for crop in @sim.crops {
    if crop == Radish ||
      crop.info().opens <= world.day ||
      world.seed_count(crop) > 0 {
      hands.push(Seed(crop))
    }
  }
  if world.day >= @sim.Ware::Sprinkler.info().opens {
    hands.push(SprinklerInHand)
  }
  hands
}

///|
fn clock_text(minute : Int32) -> String {
  let tens = minute % 60 / 10
  "\{minute / 60}:\{tens}\{minute % 10}"
}

///|
fn weather_name(rain : Bool) -> String {
  if rain {
    "雨"
  } else {
    "晴れ"
  }
}

///|
/// Said when a plant that needs nothing is clicked.
fn plant_status(
  world : @sim.World,
  crop : @sim.Crop,
  x : Int32,
  y : Int32,
) -> String {
  let nights = world.plot(x, y).nights_left()
  "\{crop_name(crop)}です。今日の水は足りています。あと\{nights}回寝ると採れます(\{world.day + nights}日目)。"
}

///|
/// What a click on this cell would do, for the label by the pointer.
fn task_text(task : @sim.Task) -> String {
  let name = match task.job {
    Till => "耕す"
    Sow(crop) => "\{crop_name(crop)}をまく"
    Water => "水をやる"
    Pick(crop) => "\{crop_name(crop)}を採る"
    Mow => "野草を刈る"
    Place => "散水機を置く"
    TakeBack => "散水機を拾う"
    Tend(eggs, fed) =>
      if eggs > 0 {
        "卵\{eggs}個を採り、餌をやる"
      } else {
        "\{fed}羽に餌をやる"
      }
    Break(_) => "砕く"
  }
  if task.stamina > 0 {
    "\{name}  体力\{task.stamina}"
  } else {
    name
  }
}

///|
/// One new thing per morning: icon, color, title and what it is for.
fn news(day : Int32) -> ((Int32, Int32), Int32, String, String)? {
  match day {
    2 =>
      Some(
        (
          (5, 20),
          @kit.gold,
          "店が開きました",
          "作物は店でその場で売れます。売ったお金で種を買い、畑を広げましょう。店は地図の右、畑のとなりです。",
        ),
      )
    3 =>
      Some(
        (
          (43, 5),
          0xe8894a,
          "鉱山に入れるようになりました",
          "今日は雨で、水やりが要りません。空いた体力で、右上の鉱山から銅を集めましょう。明日から店で、銅2個ごとに散水機を1台作れます。",
        ),
      )
    4 =>
      Some(
        (
          (28, 12),
          @kit.sky,
          "店に道具が並びました",
          "散水機は、まわり8マスに毎朝水をまきます。水やりに使っていた体力を、畑を広げることや鉱山に回せます。",
        ),
      )
    5 =>
      Some(
        (
          (15, 6),
          0xf5922e,
          "新しい種が入りました",
          "カボチャは5回寝ると採れて、いちばん高く売れます。イチゴは実ったあと、毎日採れます。どちらも、早くまくほど得です。",
        ),
      )
    6 =>
      Some(
        (
          (26, 7),
          0xfff2d6,
          "鶏を飼えるようになりました",
          "店で小屋を直して鶏を買うと、毎朝卵が採れます。餌は草地の野草です。畑が空かない日にも、お金が入ります。",
        ),
      )
    9 =>
      Some(
        (
          (41, 12),
          @kit.gold,
          "残り4日です",
          "これから先は、最終日までに採れる種だけを選びましょう。店の表に、採れる日が出ます。間に合わない種は買えません。",
        ),
      )
    12 =>
      Some(
        (
          (41, 4),
          @kit.gold,
          "最後の日です",
          "今夜までに \{@sim.goal} コインあれば、谷の畑を買い取れます。実ったものを全部採りましょう。かごの中身は、寝る時に売れます。",
        ),
      )
    _ => None
  }
}
