///|
fn build_id(kind : @sim.Kind) -> String {
  match kind {
    Miner => "build_miner"
    Furnace => "build_furnace"
    Assembler => "build_assembler"
    Generator => "build_generator"
  }
}

///|
fn make_id(item : @sim.Item) -> String {
  "make_\{item.index()}"
}

///|
fn kind_color(kind : @sim.Kind) -> Int32 {
  match kind {
    Miner => 0x8a6a3c
    Furnace => 0x94473a
    Assembler => 0x41658f
    Generator => 0x62509a
  }
}

///|
fn mark_color(mark : @sim.Mark) -> Int32 {
  match mark {
    Working => @kit.good
    Hungry => @kit.gold
    Stuck => @kit.bad
    Dim => @kit.violet
  }
}

///|
fn mark_name(mark : @sim.Mark) -> String {
  match mark {
    Working => "動いている"
    Hungry => "材料を待っている"
    Stuck => "出口が詰まっている"
    Dim => "電力が足りない"
  }
}

///|
/// What a machine is, before it is placed.
fn kind_text(kind : @sim.Kind) -> String {
  match kind {
    Miner =>
      "鉱石や石炭の上に\n置きます。1分に30個\n掘り、なくなりません。"
    Furnace =>
      "鉱石を板に変えます。\n1分に20枚。\nベルトの上に置けます。"
    Assembler =>
      "2種類の材料を1つずつ\n合わせます。作る品は\n置いたあとに選べます。"
    Generator =>
      "石炭を燃やして、\n電力 \{@sim.generator_output} を出します。\nベルトの先に置きます。"
  }
}

///|
/// What the tool in hand does, as a title and a text.
fn tool_help(tool : Tool) -> (String, String) {
  match tool {
    Look =>
      (
        "調べる", "設備かベルトをクリック\nすると、くわしく\n見られます。",
      )
    Lay =>
      (
        "ベルト", "なぞって引きます。\nクリックなら、\n1マスだけ置きます。",
      )
    Take => ("撤去", "払った額が全部戻ります。")
    Build(kind) => (kind.name(), kind_text(kind))
  }
}

///|
/// What a belt does with what rides it, as a title and a text.
fn belt_help(belt : @sim.Belt) -> (String, String) {
  if belt.cross {
    (
      "立体交差", "2本のベルトが、混ざらずにまっすぐ通ります。",
    )
  } else if belt.is_fork() {
    (
      "分かれ道", "受け取れる行き先へ、順番に1個ずつ送ります。",
    )
  } else {
    ("ベルト", "横から入る品物は、交互に合流します。")
  }
}

///|
/// What is worth knowing about a machine that stands. An assembler has its
/// products there instead.
fn machine_note(kind : @sim.Kind) -> String {
  match kind {
    Miner => "掘る物はなくなりません。"
    Furnace => "鉄鉱石は鉄板に、\n銅鉱石は銅板になります。"
    Assembler => ""
    Generator =>
      "燃えている間、電力 \{@sim.generator_output} を出します。"
  }
}

///|
/// The lesson that comes with an order.
fn lesson(order : Int32) -> Array[String] {
  match order {
    1 =>
      [
        "新しい設備「炉」。鉄鉱石を鉄板に変えます。今あるベルトの上に置くだけで、間に入ります。",
        "設備の右上の印で、動いているか、待っているか、詰まっているかが分かります。",
      ]
    2 =>
      [
        "新しい設備「組立機」。鉄板と銅板を1つずつ合わせて、歯車を作ります。銅鉱石も掘り、炉で銅板にして届けましょう。",
        "ベルトの途中からなぞると枝分かれし、まっすぐ横切ると立体交差になります。",
      ]
    3 =>
      [
        "新しい設備「発電機」。石炭を運ぶと電力が出ます。モーターは、電動の組立機で歯車と銅板から作ります。",
        "ほかの設備も電動にすると2倍の速さになります。電力が足りないと、電動の設備が全部遅くなります。",
      ]
    _ =>
      [
        "最後の注文です。時計は、モーターと歯車から作ります。歯車はモーターにも使うので、2つに分けましょう。",
        "作る量が増えます。どこがいちばん遅いか、始めから見直してみましょう。",
      ]
  }
}

///|
/// The place a cause points at, for sentences and for the results.
fn cause_place(cause : @sim.Cause) -> String {
  match cause {
    Missing(item) => "\{item.name()}を作る設備"
    Slow(item) => "\{item.name()}の\{item.recipe().kind.name()}"
    Unlinked(item) => "\{item.name()}の通り道"
    Power => "電力"
    Fuel => "発電機の石炭"
  }
}

///|
/// What helps against it.
fn Factory::advice(self : Factory, cause : @sim.Cause) -> String {
  match cause {
    Missing(item) => missing_advice(item)
    Slow(item) => {
      let recipe = item.recipe()
      let kind = recipe.kind.name()
      if self.world.unlocked(Generator) && !recipe.electric {
        "\{kind}を増やすか、電動にしましょう。"
      } else {
        "\{kind}を増やしましょう。"
      }
    }
    Unlinked(item) =>
      "\{item.name()}の行き先と、ベルトに混ざった品物を見直しましょう。"
    Power =>
      "発電機を増やすか、電動の設備を減らしましょう。"
    Fuel => "石炭を発電機へもっと運びましょう。"
  }
}

///|
fn missing_advice(item : @sim.Item) -> String {
  let recipe = item.recipe()
  match recipe.kind {
    Furnace =>
      "\{recipe.inputs[0].name()}が流れるベルトの上に「炉」を置きましょう。"
    Assembler =>
      "「組立機」を置き、\{recipe.inputs[0].name()}と\{recipe.inputs[1].name()}を別々のベルトで届けましょう。"
    _ => "\{item.name()}の上に「採掘機」を置きましょう。"
  }
}
