///|
/// What the card about an item says before it is used.
fn Rogue::describe(self : Rogue, slot : Int32) -> Array[(String, Int32)] {
  let world = self.world
  let effect = world.pack[slot].effect
  if world.knows(effect) {
    let lines = [(effect_text(effect), @kit.ink)]
    let forecast = self.forecast(effect)
    if forecast != "" {
      lines.push((forecast, @kit.gold))
    }
    return lines
  }
  let lines = [("使うまで中身は分かりません。", @kit.ink)]
  let seen : Array[String] = []
  let mut fresh = 0
  for other in @sim.effects {
    if other.is_potion() == effect.is_potion() && !world.knows(other) {
      let count = world.knowledge.seen(other)
      if count > 0 {
        seen.push("\{effect_name(other)} \{count}回")
      } else {
        fresh += 1
      }
    }
  }
  if seen.length() > 0 {
    lines.push(("前に出た中身: " + seen.join("、"), @kit.sky))
  }
  if fresh > 0 {
    lines.push(("まだ見たことのない中身: \{fresh}種", @kit.dim))
  }
  lines.push((self.weigh(effect), @kit.gold))
  lines
}

///|
/// What a recognised item would do if it were used now, or "".
fn Rogue::forecast(self : Rogue, effect : @sim.Effect) -> String {
  let world = self.world
  match effect {
    Heal =>
      if world.hp == world.max_hp {
        "HPは満ちています。今使ってももどりません。"
      } else {
        "今使うと、HPは\{world.hp}から\{world.hp + world.cure_amount()}になります。"
      }
    Fire => {
      let near = world.visible().filter(foe => self.burns(foe.at))
      let falls = near.filter(foe => {
        foe.hp + foe.kind.stats().armor <= world.fire_damage()
      })
      "今使うと、\{near.length()}体に\{world.fire_damage()}の傷。\{falls.length()}体が倒れます。"
    }
    Fear =>
      "今、見えていて起きている敵は\{world.foes().length()}体です。"
    Poison | Sleep | Alarm => "使わないほうがよさそうです。"
    _ => ""
  }
}

///|
/// Whether this is a good moment to try something unknown.
fn Rogue::weigh(self : Rogue, effect : @sim.Effect) -> String {
  let world = self.world
  if world.foes().length() > 0 {
    "敵が見えています。悪い中身なら、危険が増します。"
  } else if effect.is_potion() && world.hp * 10 > world.max_hp * 8 {
    "敵はいません。ただ、HPが満ちているので、治癒だとむだになります。"
  } else if world.hp * 2 < world.max_hp {
    "敵はいませんが、HPが低めです。休んでからのほうが安全です。"
  } else {
    "敵はいません。悪い中身でも立て直せます。"
  }
}

///|
fn Rogue::burns(self : Rogue, at : Int32) -> Bool {
  self.world.lit[at] && @sim.gap(at, self.world.at) <= @sim.fire_radius
}

///|
/// The result card: what ended the attempt, what was left unused, and one thing
/// to do differently.
fn Rogue::review(self : Rogue) -> Array[String] {
  let world = self.world
  let lines : Array[String] = []
  let place = floor_name(world.depth)
  match world.cause {
    Nobody =>
      lines.push(
        "\{world.turn}ターンで、地の底の灯にたどり着きました。",
      )
    Killed(kind) =>
      lines.push(
        "\{place}、\{world.turn}ターンで\{monster_name(kind)}に倒されました。",
      )
    Cold =>
      lines.push(
        "\{place}で、たいまつが消えて寒さに倒れました。",
      )
  }
  let warned = world.turn - world.alarm_since
  if world.cause is Killed(_) && world.alarm_since >= 0 && warned > 0 {
    lines.push(
      "危険の知らせが出てから倒れるまで、\{warned}ターンありました。",
    )
  }
  let unused = world.pack.map(stack => {
    let known = item_name(world, stack.effect)
    if world.knows(stack.effect) {
      known
    } else {
      "\{known}(\{effect_name(stack.effect)})"
    }
  })
  if unused.length() > 0 {
    let more = if unused.length() > 4 {
      "ほか\{unused.length() - 4}種"
    } else {
      ""
    }
    lines.push(
      "使わなかった物: " +
      unused.iter().take(4).to_array().join("、") +
      more,
    )
  }
  lines.push("倒した敵 \{self.kills}体  レベル \{world.level}")
  lines.push(self.next_try())
  let learned = world.knowledge.facts() - self.facts_before
  if learned > 0 {
    lines.push(
      "分かったことが\{learned}件増えました。次の挑戦でも見られます。",
    )
  }
  lines
}

///|
fn Rogue::next_try(self : Rogue) -> String {
  let world = self.world
  let ready = (effect : @sim.Effect) => world.slot_of(effect) is Some(_)
  match world.cause {
    Nobody =>
      if self.opened.length() < 4 {
        "次は、途中の階のかぎ穴の扉も開けてみてください。"
      } else {
        "次は、もっと少ないターンで灯まで進んでみてください。"
      }
    Cold =>
      "次は、油が150を切ったら階段へ向かってみてください。降りると\{@sim.stair_oil}増えます。"
    Killed(kind) =>
      if ready(Heal) {
        "次は、HPが半分を切ったら治癒の薬を使ってみてください。"
      } else if ready(Teleport) || ready(Fear) {
        "次は、危険の知らせが出たら、すぐに巻物で逃げてみてください。"
      } else if world.pack.iter().any(stack => !world.knows(stack.effect)) {
        "次は、分からない物を安全な時に試し、逃げ道を1つ知っておいてください。"
      } else {
        "次は、\{monster_name(kind)}に気をつけてください。\{monster_trait(kind)}"
      }
  }
}
