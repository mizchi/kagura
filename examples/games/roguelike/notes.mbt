///|
/// Short enough for one line of the notes.
fn effect_note(effect : @sim.Effect) -> String {
  match effect {
    Heal => "HPが7割もどり、毒が消えます"
    Haste => "14ターン、2倍の速さで動けます"
    Might => "25ターン、与える傷が4増えます"
    Sleep => "4ターン動けません"
    Poison => "7ターン、HPが減ります"
    Teleport => "遠くの部屋へ飛びます"
    Fear => "見えている敵が逃げます"
    Fire => "3マス以内の敵を焼きます"
    Map => "階の地図がすべて分かります"
    Alarm => "階の敵が起きて集まります"
  }
}

///|
/// Everything observed so far, over all attempts.
fn Rogue::draw_notes(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let known = self.world.knowledge
  canvas.modal(alpha=0.86)
  canvas.panel(20.0, 14.0, 920.0, 512.0, border=@kit.violet)
  canvas.text(40.0, 26.0, "分かったこと", size=1.5, color=@kit.gold)
  canvas.text(
    200.0,
    32.0,
    "挑戦\{known.attempts}回  灯に着いた\{known.wins}回  一番深い所 \{floor_name(known.deepest.max(1))}",
    color=@kit.dim,
  )
  for i, kind in @sim.monster_kinds {
    let y = 62.0 + i.to_double() * 45.0
    let record = known.record(kind)
    if record.met == 0 {
      canvas.tile(monster_icon(kind), 36.0, y + 2.0, 0x2a3346)
      canvas.text(80.0, y + 10.0, "まだ会っていません", color=@kit.dim)
      continue
    }
    canvas.tile(monster_icon(kind), 36.0, y + 2.0, monster_color(kind))
    canvas.text(80.0, y + 1.0, monster_name(kind), color=monster_color(kind))
    let worst = if record.worst > 0 {
      "一番の傷 \{record.worst}"
    } else {
      "傷はまだ受けていません"
    }
    let deaths = if record.deaths > 0 {
      "  倒された \{record.deaths}回"
    } else {
      ""
    }
    canvas.text(
      164.0,
      y + 1.0,
      "倒した \{record.killed}体  \{worst}\{deaths}",
      color=@kit.dim,
    )
    canvas.text(
      80.0,
      y + 20.0,
      if record.trait_seen || kind == Rat {
        monster_trait(kind)
      } else {
        "戦い方はまだ分かりません。"
      },
      color=if record.trait_seen || kind == Rat { @kit.ink } else { @kit.dim },
    )
  }
  for i, effect in @sim.effects {
    let y = 62.0 + i.to_double() * 40.0
    let count = known.seen(effect)
    if count == 0 {
      canvas.tile(item_icon(effect), 608.0, y + 2.0, 0x2a3346)
      canvas.text(
        652.0,
        y + 9.0,
        "まだ見ていない\{item_noun(effect)}",
        color=@kit.dim,
      )
      continue
    }
    canvas.tile(item_icon(effect), 608.0, y + 2.0, @kit.violet)
    canvas.text(652.0, y + 1.0, "\{effect_name(effect)}の\{item_noun(effect)}")
    canvas.text(920.0, y + 1.0, "\{count}回", align=Right, color=@kit.dim)
    canvas.text(652.0, y + 19.0, effect_note(effect), color=@kit.dim)
  }
  canvas.text(
    40.0,
    490.0,
    "ここに書いたことは、倒れても残ります。薬の色と巻物の印は、挑戦のたびに変わります。",
    color=@kit.dim,
  )
  canvas.button(
    "close",
    760.0,
    480.0,
    164.0,
    34.0,
    "閉じる  [K]",
    hotkey=Char('K'),
  )
  |> ignore
}
