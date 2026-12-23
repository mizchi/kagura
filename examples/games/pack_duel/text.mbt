///|
fn kind_name(kind : @sim.Kind) -> String {
  match kind {
    Dagger => "短剣"
    Sword => "剣"
    Spear => "槍"
    Axe => "大斧"
    Buckler => "小盾"
    Tower => "大盾"
    Apple => "りんご"
    Whetstone => "砥石"
    Plate => "鉄板"
    Hourglass => "砂時計"
    Vial => "毒びん"
    Flag => "旗"
    Spikes => "とげ"
    Mail => "鎖の服"
    Charm => "お守り"
    Hammer => "大槌"
    Cauldron => "毒の釜"
    Chain => "重い鎖"
  }
}

///|
fn kind_icon(kind : @sim.Kind) -> (Int32, Int32) {
  match kind {
    Dagger => (34, 6)
    Sword => (34, 7)
    Spear => (36, 3)
    Axe => (40, 7)
    Buckler => (41, 3)
    Tower => (38, 3)
    Apple => (33, 18)
    Whetstone => (34, 10)
    Plate => (15, 15)
    Hourglass => (41, 12)
    Vial => (34, 13)
    Flag => (17, 8)
    Spikes => (22, 0)
    Mail => (33, 1)
    Charm => (43, 7)
    Hammer => (37, 7)
    Cauldron => (5, 14)
    Chain => (12, 13)
  }
}

///|
/// Icon color, and the hue of the cells under it.
fn kind_color(kind : @sim.Kind) -> Int32 {
  match kind {
    Vial => 0xb6e86a
    Hourglass => 0xd9b3ff
    _ =>
      match kind.spec().class {
        Weapon => if kind.mighty() { @kit.bad } else { 0xffb48a }
        Guard => 0x8ec9ff
        Food => 0x8fe39a
        Helper => 0xffd98a
        Worn => 0xc9d0e0
      }
  }
}

///|
fn effect_color(effect : @sim.Effect) -> Int32 {
  match effect {
    Damage => @kit.orange
    Shield => @kit.sky
    Speed => @kit.violet
    Venom => 0xb6e86a
    Thorn => @kit.bad
  }
}

///|
fn effect_text(link : @sim.Link) -> String {
  match link.effect {
    Damage | Shield => "+\{link.amount}"
    Speed => "+\{link.amount}%"
    Venom => "毒\{link.amount}"
    Thorn => "刺\{link.amount}"
  }
}

///|
/// One decimal, from tenths.
fn tenths(value : Int32) -> String {
  "\{value / 10}.\{value % 10}"
}

///|
fn seconds(ticks : Int32) -> String {
  tenths((ticks + 3) / 6)
}

///|
/// What one use does and how often, with the neighbors' help counted in.
fn power_line(piece : @sim.Piece, power : @sim.Power) -> String {
  let parts : Array[String] = []
  if power.damage > 0 {
    parts.push("\{power.damage}ダメージ")
  }
  if power.venom > 0 {
    parts.push("毒\{power.venom}")
  }
  if power.shield > 0 {
    parts.push("盾\{power.shield}")
  }
  if power.thorn > 0 {
    parts.push("刺\{power.thorn}")
  }
  if power.heal > 0 {
    parts.push("回復\{power.heal}")
  }
  if power.snare > 0 {
    parts.push("足止め\{seconds(power.snare)}秒")
  }
  if power.period > 0 {
    parts.join("・") + " / \{seconds(power.period)}秒ごと"
  } else {
    trait_line(piece.kind, piece.level)
  }
}

///|
/// What a tool is for, in one or two short sentences.
fn trait_line(kind : @sim.Kind, level : Int32) -> String {
  let value = kind.spec().value[level - 1]
  match kind {
    Dagger =>
      "速い武器。1回ごとに足される砥石とよく合います。"
    Sword => "扱いやすい武器。2マス使います。"
    Spear => "相手の盾を無視して当たります。"
    Axe => "重い武器。砂時計で速くすると強くなります。"
    Buckler => "ダメージを受け止める盾をためます。"
    Tower => "一度にたくさんの盾をためます。"
    Apple => "体力を回復します。"
    Whetstone => "隣の武器のダメージを +\{value}。"
    Plate => "隣の盾の道具の効果を +\{value}。"
    Hourglass => "隣の道具を \{value}% 速くします。"
    Vial =>
      "隣の武器に毒\{value}をつけます。毒は毎秒\{value}、3秒続き、盾では防げません。"
    Flag =>
      "隣に武器が3つそろうと、その全部のダメージを +\{value}。"
    Spikes =>
      "隣の盾の道具が動くたびに、相手に \{value} ダメージ。"
    Mail => "受けるダメージを1回ごとに \{value} 減らします。"
    Charm => "1戦で構えられる回数を \{value} 増やします。"
    Hammer => "大技。重い一撃です。"
    Cauldron =>
      "大技。毎秒\{value}の毒が3秒続きます。盾では防げません。"
    Chain =>
      "大技。当たると、こちらの道具がしばらく止まります。"
  }
}

///|
priv struct Face {
  name : String
  icon : (Int32, Int32)
  color : Int32
  /// What to prepare for, readable from the pack.
  advice : String
}

///|
fn face(id : String) -> Face {
  match id {
    "novice" =>
      {
        name: "見習い",
        icon: (25, 0),
        color: 0xbfe3a0,
        advice: "小さな武器と盾だけ。武器を1つ足せば勝てます。",
      }
    "woodcutter" =>
      {
        name: "木こり",
        icon: (27, 1),
        color: 0xd9a66b,
        advice: "大斧が重い相手。盾か、早く倒せる武器を足しましょう。",
      }
    "thief" =>
      {
        name: "すり",
        icon: (25, 6),
        color: 0xa8b4d9,
        advice: "短剣が3本。1回は軽いので、小盾でかなり防げます。",
      }
    "gatekeeper" =>
      {
        name: "門番",
        icon: (28, 0),
        color: 0x9fc4ff,
        advice: "鉄板で強めた小盾が2つ。盾がたまるより速く削れる攻撃が要ります。",
      }
    "cook" =>
      {
        name: "料理人",
        icon: (28, 4),
        color: 0xffe0b0,
        advice: "回復しながら戦う相手。毒の釜は盾では防げないので、構えて止めます。",
      }
    "clockmaker" =>
      {
        name: "時計屋",
        icon: (24, 0),
        color: 0xd9b3ff,
        advice: "砂時計が大斧2本を速くしています。盾を厚くしましょう。",
      }
    "cutpurse" =>
      {
        name: "盗賊",
        icon: (24, 6),
        color: 0x9aa9c9,
        advice: "砥石を囲む短剣が5本。鎖の服か小盾がよく効きます。",
      }
    "poisoner" =>
      {
        name: "毒使い",
        icon: (26, 9),
        color: 0xb6e86a,
        advice: "毒は盾を抜けます。盾より、回復と攻撃を増やしましょう。",
      }
    "lancer" =>
      {
        name: "槍兵",
        icon: (31, 1),
        color: 0xffc48a,
        advice: "槍は盾を抜けます。回復か、早く倒せる攻撃を。",
      }
    "bannerman" =>
      {
        name: "旗手",
        icon: (29, 0),
        color: 0xffd166,
        advice: "旗で剣3本を強めています。重い鎖を受けると、その間に押し切られます。",
      }
    "turtle" =>
      {
        name: "盾の巨人",
        icon: (30, 6),
        color: 0x8ec9ff,
        advice: "盾が動くたびに、とげが刺さります。槍か毒なら盾を抜けます。",
      }
    "knight" =>
      {
        name: "騎士",
        icon: (30, 0),
        color: 0xc9d0ff,
        advice: "鎖の服で1回ごとに2減らされます。短剣より、剣や大斧を。",
      }
    "witch" =>
      {
        name: "魔女",
        icon: (31, 2),
        color: 0xc79bff,
        advice: "毒の短剣と釜が2つ。回復を増やし、構えは両方の釜に使います。",
      }
    "captain" =>
      {
        name: "隊長",
        icon: (28, 3),
        color: 0xffb070,
        advice: "武器も盾もそろっています。大槌は1回で90。必ず構えて止めましょう。",
      }
    _ =>
      {
        name: "女王",
        icon: (29, 3),
        color: 0xff9fc0,
        advice: "大槌と重い鎖の2つの大技。構えは大槌に残しましょう。",
      }
  }
}

///|
/// One sentence for a tool that has just come on sale.
fn news_line(kind : @sim.Kind) -> String {
  match kind {
    Apple => "りんご: 体力を回復。長い戦いに。"
    Plate => "鉄板: 隣の盾の道具を強くします。"
    Hourglass => "砂時計: 隣の道具を速くします。"
    Axe => "大斧: 重い武器。砂時計と合います。"
    Spear => "槍: 盾の厚い相手に。盾を抜けます。"
    Mail => "鎖の服: 短剣の多い相手に。"
    Vial => "毒びん: 隣の武器に、盾を抜く毒を。"
    Flag => "旗: 武器を3つ隣に置くと全部強化。"
    Spikes => "とげ: 隣の盾で攻撃もできます。"
    Tower => "大盾: 一度にたくさん防ぎます。"
    Charm => "お守り: 構えの回数が増えます。"
    kind => kind_name(kind)
  }
}

///|
/// The rule that starts with this match, if any.
fn rule_news(round : Int32) -> String {
  if round == @sim.widen_since {
    "「袋を広げる」で、置けるマスを増やせるようになりました。"
  } else if round == @sim.merge_since {
    "同じ道具を重ねると★が増えて強くなり、マスも節約できます。"
  } else {
    ""
  }
}

///|
/// Seven characters that say what a card is worth.
fn offer_line(kind : @sim.Kind) -> String {
  let spec = kind.spec()
  let value = spec.value[0]
  match kind {
    Whetstone => "隣の武器+\{value}"
    Plate => "隣の盾+\{value}"
    Hourglass => "隣を\{value}%速く"
    Vial => "隣の武器に毒"
    Flag => "武器3つに+\{value}"
    Spikes => "隣の盾で攻撃"
    Mail => "受ける傷-\{value}"
    Charm => "構え+\{value}回"
    _ => {
      let word = match spec.class {
        Guard => "盾"
        Food => "回復"
        _ => "攻撃"
      }
      "\{word}\{value} \{seconds(spec.period)}秒"
    }
  }
}
