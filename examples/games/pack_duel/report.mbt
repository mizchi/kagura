///|
/// One line of the fight report: what a tool did, and how much.
priv struct Deed {
  kind : @sim.Kind
  name : String
  text : String
  amount : Int32
  color : Int32
}

///|
/// Everything a side's tools did, largest first.
fn deeds(fighter : @sim.Fighter, enemy : @sim.Fighter) -> Array[Deed] {
  let list : Array[Deed] = []
  for slot in fighter.slots {
    let { kind, level, .. } = slot.piece
    let name = kind_name(kind) + (if level > 1 { " ★\{level}" } else { "" })
    let add = (text : String, amount : Int32, color : Int32) => {
      if amount > 0 {
        list.push({ kind, name, text, amount, color, })
      }
    }
    add("ダメージ", slot.dealt, 0xffb48a)
    add("盾", slot.guarded, 0x8ec9ff)
    add("回復", slot.healed, 0x8fe39a)
    // A vial's help is the venom counted below.
    if kind != Vial {
      add("隣を強化", slot.helped, 0xffd98a)
    }
  }
  if enemy.venom_taken > 0 {
    list.push({
      kind: Vial,
      name: "毒",
      text: "ダメージ",
      amount: enemy.venom_taken,
      color: effect_color(Venom),
    })
  }
  list.sort_by((a, b) => b.amount - a.amount)
  list
}

///|
fn PackDuel::draw_report(self : PackDuel, canvas : @kit.Canvas) -> Unit {
  guard self.run.duel is Some(duel) else { return }
  let run = self.run
  let won = duel.winner is Some(Mine)
  let w = 700.0
  let (x, y) = @kit.window(
    canvas,
    w,
    440.0,
    if won {
      "勝ち"
    } else {
      "負け"
    },
    y=44.0,
    color=if won { @kit.gold } else { @kit.bad },
    head=16.0,
  )
  let rival = face(run.ladder[self.fought()].id)
  let mine = deeds(duel.mine, duel.theirs)
  let theirs = deeds(duel.theirs, duel.mine)
  draw_deeds(canvas, x + 24.0, y + 62.0, "あなたの道具", mine)
  draw_deeds(canvas, x + 362.0, y + 62.0, "\{rival.name}の道具", theirs)
  let lesson = self.lesson_of(duel)
  canvas.paragraph(x + 24.0, y + 292.0, w - 48.0, lesson) |> ignore
  let pay = if won {
    "賞金 \{run.earned} ゴールド。"
  } else if run.phase == Beaten {
    "これで\{@sim.losses_allowed}敗です。"
  } else {
    "賞金 \{@sim.income} と、立て直しの \{@sim.recovery} ゴールド。次も同じ相手なので、いま見た袋に備えられます。"
  }
  canvas.paragraph(x + 24.0, y + 336.0, w - 48.0, pay, color=@kit.gold)
  |> ignore
  canvas.button(
    "next",
    370.0,
    y + 382.0,
    220.0,
    44.0,
    if run.phase is (Champion | Beaten) {
      "結果を見る [Enter]"
    } else {
      "次の店へ [Enter]"
    },
    hotkey=Enter,
    color=0x3c7a4e,
  )
}

///|
/// The largest deeds of a side, each with a bar behind it.
fn draw_deeds(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  title : String,
  list : Array[Deed],
) -> Unit {
  canvas.text(x, y, title, color=@kit.dim)
  let w = 314.0
  let most = list.get(0).map_or(1.0, first => first.amount.to_double())
  for i, deed in list.iter().take(7) {
    let top = y + 26.0 + i.to_double() * 28.0
    let part = w * deed.amount.to_double() / most
    canvas.rect(x, top - 3.0, w, 24.0, 0x10151f)
    canvas.rect(x, top - 3.0, part, 24.0, deed.color, alpha=0.22)
    let color = kind_color(deed.kind)
    canvas.tile(kind_icon(deed.kind), x + 6.0, top, color, size=1.0)
    canvas.text(x + 28.0, top, deed.name)
    canvas.text(
      x + 306.0,
      top,
      deed.amount.to_string(),
      align=Right,
      color=deed.color,
    )
    canvas.text(x + 264.0, top, deed.text, align=Right, color=0xc5d0ea)
  }
}

///|
/// What to take from a fight: the big attacks first, then the balance.
fn PackDuel::lesson_of(self : PackDuel, duel : @sim.Duel) -> String {
  let me = duel.mine
  let parts : Array[String] = []
  if me.parried > 0 {
    parts.push("大技を\{me.parried}回止めました。")
  }
  if me.smashed > 0 {
    let cost = if me.smash_taken > 0 {
      "(\{me.smash_taken}ダメージ)"
    } else {
      ""
    }
    parts.push("大技を\{me.smashed}回受けました\{cost}。")
    if me.braces > 0 {
      parts.push("構えは\{me.braces}回残っていました。")
    }
  }
  if duel.winner is Some(Mine) {
    if me.hp * 4 < me.max_hp {
      parts.push("体力は残り\{me.hp.max(0)}の接戦でした。")
    }
    return parts.join("")
  }
  let { to_win, to_lose, } = self.outlook.braced
  parts.push(
    if self.outlook.braced.wins() {
      "構えを合わせれば勝てる並びでした。"
    } else if duel.theirs.shielded() * 3 > duel.theirs.max_hp {
      "相手の盾が合計\{duel.theirs.shielded()}を防ぎました。攻撃を増やすか、槍や毒で盾を抜きましょう。"
    } else {
      "全部構えても、倒すのに\{seconds(to_win)}秒、倒されるのに\{seconds(to_lose)}秒の並びでした。攻撃か守りを足しましょう。"
    },
  )
  parts.join("")
}
