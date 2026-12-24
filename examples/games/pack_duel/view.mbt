///|
impl @kit.Game for PackDuel with fn draw(self, canvas) {
  canvas.rect(0.0, 0.0, 960.0, 540.0, 0x141a29)
  self.draw_status(canvas)
  match self.screen.current() {
    Fight | Report | Over if self.run.duel is Some(duel) =>
      self.draw_fight(canvas, duel)
    _ => self.draw_shop(canvas)
  }
  self.notice.bar(
    canvas,
    8.0,
    488.0,
    944.0,
    46.0,
    hint=() => self.hint(),
    color=if self.lesson { @kit.orange } else { @kit.sky },
  )
  match self.screen.current() {
    Title => draw_title(canvas)
    Report => self.draw_report(canvas)
    Over => {
      let won = self.run.phase == Champion
      @kit.result_card(
        canvas,
        won~,
        title=if won {
          "優勝しました"
        } else {
          "\{self.run.wins}勝で終わりました"
        },
        lines=self.review(),
      )
    }
    _ => ()
  }
}

///|
fn draw_title(canvas : @kit.Canvas) -> Unit {
  @kit.title_card(
    canvas,
    title="背負い袋の決闘",
    goal="店で道具を買い、袋に並べて、相手の袋と自動で戦います。\{@sim.wins_needed}勝すれば優勝、\{@sim.losses_allowed}敗で終わりです。",
    steps=[
      {
        icon: (47, 4),
        color: 0xd9a66b,
        text: "道具をクリックして持ち、袋のマスをクリックして置きます。ドラッグでも置けます。",
      },
      {
        icon: kind_icon(Whetstone),
        color: kind_color(Whetstone),
        text: "上下左右に隣り合うと強くなる組み合わせがあります。つながると、矢印と数字が出ます。",
      },
      {
        icon: kind_icon(Hammer),
        color: @kit.bad,
        text: "戦いは自動。相手の赤い道具の大技だけは、「構える」を合わせて止めます。1戦に2回までです。",
      },
    ],
    controls="マウスかタッチ  /  R 回す   Space 構える   F 早送り   M 消音",
  )
}

///|
/// Wins or losses so far, out of as many as decide the run.
fn draw_marks(
  canvas : @kit.Canvas,
  x : Double,
  name : String,
  icon : (Int32, Int32),
  color : Int32,
  count : Int32,
  most : Int32,
) -> Unit {
  canvas.text(x, 12.0, name, color=@kit.dim)
  for i in 0..<most {
    let color = if i < count { color } else { 0x3a4460 }
    canvas.tile(icon, x + 38.0 + i.to_double() * 20.0, 12.0, color, size=1.0)
  }
}

///|
fn PackDuel::draw_status(self : PackDuel, canvas : @kit.Canvas) -> Unit {
  let { round, wins, losses, gold, .. } = self.run
  canvas.text(12.0, 12.0, "第\{round}戦", color=@kit.ink)
  draw_marks(
    canvas,
    100.0,
    "勝ち",
    (40, 16),
    @kit.gold,
    wins,
    @sim.wins_needed,
  )
  draw_marks(
    canvas,
    330.0,
    "負け",
    (38, 11),
    @kit.bad,
    losses,
    @sim.losses_allowed,
  )
  let left = @sim.losses_allowed - losses
  if left > 0 {
    canvas.text(
      436.0,
      12.0,
      "あと\{left}敗で終わり",
      color=if left == 1 { @kit.bad } else { @kit.dim },
    )
  }
  canvas.tile((41, 4), 832.0, 4.0, @kit.gold)
  canvas.text(948.0, 12.0, "\{gold} ゴールド", align=Right, color=@kit.gold)
}

///|
/// Explain the end by the rival who caused it.
fn PackDuel::review(self : PackDuel) -> Array[String] {
  let run = self.run
  if run.phase == Champion {
    return if run.losses == 0 {
      [
        "\{run.wins}戦全勝です。",
        "次は、使わなかった道具で並べてみましょう。",
      ]
    } else {
      [
        "\{run.wins}勝\{run.losses}敗で勝ち抜きました。",
        "負けた相手: " +
        run.lost_to.map(step => face(run.ladder[step].id).name).join("、"),
        "次は全勝を目指しましょう。",
      ]
    }
  }
  let rival = face(run.rival().id)
  let lines = ["最後の相手は\{rival.name}でした。", rival.advice]
  if run.duel is Some(duel) {
    lines.push(self.lesson_of(duel))
  }
  lines
}
