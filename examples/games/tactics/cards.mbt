///|
fn draw_title(canvas : @kit.Canvas) -> Unit {
  @kit.title_card(
    canvas,
    title="二つの本陣",
    goal="部隊を1体ずつ動かす、交代制の陣取りです。敵を全滅させるか、敵の本陣を占領すると勝ちです。",
    steps=[
      {
        icon: (30, 9),
        color: team_color(Blue),
        text: "青い部隊をクリックして、水色のマスへ動かす。隣の敵を攻撃できます。",
      },
      {
        icon: (30, 14),
        color: @kit.bad,
        text: "攻撃する前に、与えるダメージと受ける反撃が数で出ます。運はありません。",
      },
      {
        icon: (6, 19),
        color: team_color(Red),
        text: "歩兵を建物の上に置き、「占領」を2回すると、自分のものになります。",
      },
    ],
    controls="マウスかタッチ  /  N 次の部隊   Space ターン終了   F 早送り   M 消音",
  )
  canvas.button("map2", 330.0, 482.0, 140.0, 30.0, "地図2から始める")
  canvas.button("map3", 490.0, 482.0, 140.0, 30.0, "地図3から始める")
}

///|
/// What is new on this map, and the choice of who moves first.
fn Tactics::draw_briefing(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let w = 660.0
  let (x, y) = @kit.window(
    canvas,
    w,
    432.0,
    map_title(self.stage),
    border=@kit.panel_border,
  )
  canvas.paragraph(
    x + 30.0,
    y + 70.0,
    w - 60.0,
    "敵の本陣の占領か、敵の全滅で勝ち。\{self.world.stage.limit}ターンで決まらなければ、家の多い方が勝ちです。",
  )
  |> ignore
  draw_lessons(canvas, self.stage, x + 34.0, y + 124.0)
  draw_sides(canvas, x + 40.0, y + 274.0)
}

///|
/// The three things a map introduces, one below the other.
fn draw_lessons(
  canvas : @kit.Canvas,
  stage : Int32,
  x : Double,
  y : Double,
) -> Unit {
  let pitch = 46.0
  fn lesson(index : Int32, name : String, text : String) {
    let top = y + index.to_double() * pitch
    canvas.text(x + 50.0, top - 1.0, name, color=@kit.gold)
    canvas.text(x + 50.0, top + 18.0, text)
  }

  fn unit(index : Int32, kind : @sim.UnitKind) {
    let top = y + index.to_double() * pitch
    draw_symbol(canvas, kind, x, top, 2.0, team_color(Blue))
  }

  if stage == 1 {
    canvas.tile((0, 19), x, y, unowned)
    lesson(
      0,
      "家と資金",
      "家1つにつき、毎ターン \{@sim.income} の資金が入ります。",
    )
    draw_factory(canvas, x, y + pitch, 2.0, team_color(Blue))
    lesson(
      1, "工場", "青い工場をクリックすると、資金で部隊を作れます。",
    )
    unit(2, Tank)
    lesson(
      2, "戦車", "歩兵に強く、足も速い。建物の占領はできません。",
    )
  } else {
    unit(0, Rocketeer)
    lesson(
      0, "対戦車兵", "戦車と砲に強く、歩兵に弱い。占領もできます。",
    )
    unit(1, Cannon)
    lesson(
      1, "砲", "2〜3マス先を撃ち、反撃されません。動いた番は撃てません。",
    )
    let (right, top) = (x + 28.0, y + pitch * 2.0 + 4.0)
    canvas.polygon(
      [(right, top), (right, top + 24.0), (right - 24.0, top)],
      @kit.bad,
    )
    lesson(
      2, "赤い三角", "次の番に、敵の攻撃が届くマスです。砲は外に置きましょう。",
    )
  }
}

///|
/// The choice of who moves first, with what each side of it brings.
fn draw_sides(canvas : @kit.Canvas, x : Double, y : Double) -> Unit {
  canvas.text(
    480.0,
    y,
    "どちらで始めますか",
    align=Center,
    color=@kit.dim,
  )
  fn side(id : String, left : Double, key : Char, label : String) {
    canvas.button(
      id,
      left,
      y + 28.0,
      270.0,
      46.0,
      "\{label}  [\{key}]",
      hotkey=Char(key),
      color=0x3c7a4e,
    )
  }

  fn note(left : Double, text : String) {
    canvas.text(left + 135.0, y + 88.0, text, align=Center, color=soft)
  }

  let right = x + 310.0
  side("first", x, '1', "先に動く")
  side("second", right, '2', "後に動く・歩兵 +1")
  note(
    x, "家も攻撃も、あなたが先です。\n敵の前線に歩兵が1体増えます。",
  )
  note(
    right, "家も攻撃も、敵が先です。\n前線に歩兵が1体増えます。",
  )
}

///|
fn Tactics::draw_result(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let won = self.won()
  let last = self.stage == @sim.stages.length() - 1
  @kit.result_card(
    canvas,
    won~,
    title=if won {
      if last {
        "すべての地図に勝利"
      } else {
        "地図\{self.stage + 1}に勝利"
      }
    } else {
      "地図\{self.stage + 1}で敗北"
    },
    lines=self.review(),
    retry=if won {
      "この地図をもう一度"
    } else {
      "同じ条件でもう一度"
    },
    next=if !won {
      "歩兵+1で再戦"
    } else if last {
      "最初の地図へ"
    } else {
      "次の地図へ"
    },
  )
}
