///|
fn Tactics::draw_title(_self : Tactics, canvas : @kit.Canvas) -> Unit {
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
  canvas.button(
    "map2",
    330.0,
    482.0,
    140.0,
    30.0,
    "地図2から始める",
    size=1.0,
  )
  |> ignore
  canvas.button(
    "map3",
    490.0,
    482.0,
    140.0,
    30.0,
    "地図3から始める",
    size=1.0,
  )
  |> ignore
}

///|
/// What is new on this map, and the choice of who moves first.
fn Tactics::draw_briefing(self : Tactics, canvas : @kit.Canvas) -> Unit {
  canvas.modal()
  let (x, y, w, h) = (150.0, 54.0, 660.0, 432.0)
  canvas.panel(x, y, w, h)
  canvas.text(
    480.0,
    y + 22.0,
    map_title(self.stage),
    size=2.0,
    align=Center,
    color=@kit.gold,
  )
  let limit = self.world.stage.limit
  canvas.paragraph(
    x + 30.0,
    y + 70.0,
    w - 60.0,
    "敵の本陣の占領か、敵の全滅で勝ち。\{limit}ターンで決まらなければ、家の多い方が勝ちです。",
  )
  |> ignore
  fn row(index : Int32, name : String, text : String) {
    let top = y + 124.0 + index.to_double() * 46.0
    canvas.text(x + 84.0, top - 1.0, name, color=@kit.gold)
    canvas.text(x + 84.0, top + 18.0, text)
  }

  fn picture(index : Int32, kind : @sim.UnitKind) {
    draw_symbol(
      canvas,
      kind,
      x + 34.0,
      y + 124.0 + index.to_double() * 46.0,
      2.0,
      team_color(Blue),
    )
  }

  if self.stage == 1 {
    canvas.tile((0, 19), x + 34.0, y + 124.0, 0xe9e6da)
    row(
      0,
      "家と資金",
      "家1つにつき、毎ターン \{@sim.income} の資金が入ります。",
    )
    draw_factory(canvas, x + 34.0, y + 170.0, 2.0, team_color(Blue))
    row(
      1, "工場", "青い工場をクリックすると、資金で部隊を作れます。",
    )
    picture(2, Tank)
    row(
      2, "戦車", "歩兵に強く、足も速い。建物の占領はできません。",
    )
  } else {
    picture(0, Rocketeer)
    row(
      0, "対戦車兵", "戦車と砲に強く、歩兵に弱い。占領もできます。",
    )
    picture(1, Cannon)
    row(
      1, "砲", "2〜3マス先を撃ち、反撃されません。動いた番は撃てません。",
    )
    canvas.polygon(
      [(x + 62.0, y + 220.0), (x + 62.0, y + 244.0), (x + 38.0, y + 220.0)],
      @kit.bad,
    )
    row(
      2, "赤い三角", "次の番に、敵の攻撃が届くマスです。砲は外に置きましょう。",
    )
  }
  canvas.text(
    480.0,
    y + 274.0,
    "どちらで始めますか",
    align=Center,
    color=@kit.dim,
  )
  canvas.button(
    "first",
    x + 40.0,
    y + 302.0,
    270.0,
    46.0,
    "先に動く  [1]",
    hotkey=Char('1'),
    color=0x3c7a4e,
  )
  |> ignore
  canvas.button(
    "second",
    x + 350.0,
    y + 302.0,
    270.0,
    46.0,
    "後に動く・歩兵 +1  [2]",
    hotkey=Char('2'),
    color=0x3c7a4e,
  )
  |> ignore
  canvas.text(
    x + 175.0,
    y + 362.0,
    "家も攻撃も、あなたが先です。\n敵の前線に歩兵が1体増えます。",
    align=Center,
    color=0xc5d0ea,
  )
  canvas.text(
    x + 485.0,
    y + 362.0,
    "家も攻撃も、敵が先です。\n前線に歩兵が1体増えます。",
    align=Center,
    color=0xc5d0ea,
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
