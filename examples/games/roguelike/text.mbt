///|
/// The number key that picks this slot.
fn slot_key(slot : Int32) -> Int32 {
  (slot + 1) % 10
}

///|
/// The one line under the board: what to do now, or what is about to go wrong.
fn Rogue::hint(self : Rogue) -> (String, Int32) {
  match self.world.status {
    Lost => return ("HPが0になりました。", @kit.bad)
    Won => return ("灯にたどり着きました。", @kit.gold)
    Playing => ()
  }
  let alarm = self.alarm()
  // An answer to a command goes before any alarm.
  if self.notice.text() != "" && (self.notice.is_warning() || alarm == "") {
    return (self.notice.text(), @kit.orange)
  }
  if self.world.perks > 0 {
    return (
      "レベルが上がりました。伸ばすものを1つ選びます。", @kit.gold,
    )
  }
  if alarm == "" && self.lesson != "" && !(self.advice is Dodge(_)) {
    return (self.lesson, @kit.gold)
  }
  let color = if alarm != "" {
    @kit.bad
  } else if self.world.foes().length() > 0 {
    @kit.orange
  } else {
    @kit.sky
  }
  (alarm + self.advise(), color)
}

///|
/// How bad it is, or "" while the player is winning.
fn Rogue::alarm(self : Rogue) -> String {
  match self.world.danger() {
    Lethal => "次のターンに倒れるおそれがあります。"
    Grave =>
      if self.world.outlook() <= 0 {
        "このまま戦うと倒れる見込みです。"
      } else {
        "あと2ターンで倒れるおそれがあります。"
      }
    _ => ""
  }
}

///|
/// Put the advice of the rules into words.
fn Rogue::advise(self : Rogue) -> String {
  let world = self.world
  let foes = world.foes()
  let left = world.outlook()
  match self.advice {
    Fight(foe) => {
      let name = monster_name(foe.kind)
      if foe.mood is Asleep {
        "\{name}が寝ています。先に打つと傷が2倍です。避けて通ってもかまいません。"
      } else if !world.reaches(foe) {
        "\{name}は近づいてきません。角にかくれて待つか、こちらから近づいて打ちます。"
      } else if left <= 0 {
        "使える逃げ道がありません。\{name}から倒して数を減らします。"
      } else if foes.length() > 1 && left * 4 < world.max_hp {
        "\{name}から倒します。全部と戦うと、HPは約\{left}しか残りません。" +
        self.reserve()
      } else if foes.length() > 1 {
        "\{name}から倒します。全部と戦っても、HPは約\{left}残る見込みです。"
      } else if foes.length() == 0 {
        "逃げる\{name}に手が届きます。今なら打ち返されません。"
      } else {
        "\{name}を打てます。戦い終えたとき、HPは約\{left}残る見込みです。"
      }
    }
    Dodge(_) => {
      let name = match foes.iter().find_first(foe => foe.ready) {
        Some(foe) => monster_name(foe.kind)
        None => "敵"
      }
      "\{name}が武器を振り上げました。緑に光るマスへ1歩動くと当たりません。"
    }
    Hold =>
      if foes.length() == 0 {
        "見えない所から敵が追ってきています。「待つ」[F]で、ここで迎えます。"
      } else if left * 4 < world.max_hp {
        "近づくのを「待つ」[F]と、先に打てます。戦うとHPは約\{left.max(0)}しか残りません。" +
        self.reserve()
      } else {
        "近づくのを「待つ」[F]と、先に打てます。戦うとHPは約\{left}残る見込みです。"
      }
    Lane(_, hope) =>
      "敵が\{foes.length()}体です。緑に光る通路へ下がると1体ずつ戦え、残るHPは約\{left.max(0)}から約\{hope}に増えます。"
    Outwalk(_) =>
      "足のおそい敵だけです。緑に光るマスのほうへ歩けば逃げられます。"
    Flee(_, far) =>
      "階段まで\{far}歩です。別の階へ移ると、となりにいる敵しかついてきません。"
    UseStairs =>
      "「階段」[V]で別の階へ逃げられます。ついてくるのは、となりの敵だけです。"
    Use(slot, effect) =>
      "\{slot_key(slot)}番の\{item_name(world, effect)}が役に立ちます。\{effect_text(effect)}"
    Gamble(slot) =>
      "分かっている逃げ道がありません。\{slot_key(slot)}番の\{look_name(world, world.pack[slot].effect)}に賭ける場面です。"
    Try(slot) =>
      "近くに敵がいません。\{slot_key(slot)}番の\{look_name(world, world.pack[slot].effect)}を試すなら今です。悪い中身でも立て直せます。"
    Rest =>
      "HPが減っています。「休む」[R]と、敵が見えるまで休みます。"
    Swap =>
      match world.weapon_here() {
        Some(weapon) =>
          "\{weapon_name(weapon)}が落ちています。\{weapon_text(weapon.kind)}「持ちかえる」[T]で使えます。"
        None => ""
      }
    Explore => self.advise_explore()
    Vault(_) =>
      "かぎ穴の扉が残っています。中は強い敵と良い物です。入るなら地図の黄色い点を押します。降りるなら「階段」[V]です。"
    Onward(_) => self.advise_onward()
  }
}

///|
/// What to fall back on when a close fight turns bad.
fn Rogue::reserve(self : Rogue) -> String {
  let world = self.world
  for effect in [@sim.Effect::Fire, Fear, Teleport, Heal] {
    for slot, stack in world.pack {
      if stack.effect == effect && world.knows(effect) {
        return "早めに\{slot_key(slot)}番の\{item_name(world, effect)}を使う手もあります。"
      }
    }
  }
  "減り方が早ければ、階段や通路へ下がります。"
}

///|
fn Rogue::advise_explore(self : Rogue) -> String {
  let world = self.world
  let floor = world.floor()
  if world.turn == 0 {
    "「探索」[Space]を押すと、まわりを調べて歩きます。敵が見えると自動で止まります。"
  } else if self.blocked is Some(Sleeper) {
    "残りは寝ている敵のそばです。もう一度「探索」[Space]でそばも通ります。降りるなら「階段」[V]です。"
  } else if floor.down >= 0 && floor.known[floor.down] {
    "階段は見つけました。この階は\{floor.explored()}%見ました。残りを探すと拾い物、降りると油が増えます。"
  } else {
    "「探索」[Space]で先を調べます。行きたい場所をクリックしても歩けます。"
  }
}

///|
fn Rogue::advise_onward(self : Rogue) -> String {
  let world = self.world
  let floor = world.floor()
  if world.depth == @sim.depth_count {
    if world.vault_door() is Some(_) {
      "灯は、かぎ穴の扉の先です。入ると強い番人が起きます。HPを満たしてから「灯へ」[V]で向かいます。"
    } else {
      "「灯へ」[V]で灯まで歩けます。灯に乗れば、番人を倒さなくても勝ちです。"
    }
  } else if world.torch <= 150 && floor.explored() < 95 {
    "たいまつは残り\{world.torch}ターンです。降りると油が\{@sim.stair_oil}増えます。「階段」[V]へ向かうころです。"
  } else if world.at == floor.down {
    "「階段」[V]をもう一度押すと、地下\{world.depth + 1}階へ降ります。"
  } else {
    "この階は見終えました。「階段」[V]で、下り階段まで歩きます。"
  }
}

///|
/// Things explained once, when they first matter.
#derive(Eq)
priv enum Lesson {
  Meet(@sim.MonsterKind)
  Potion
  Scroll
  Pack
  Closed
  Stairs
  Wounds
  Oil
}

///|
fn lesson_text(lesson : Lesson, world : @sim.World) -> String {
  match lesson {
    Meet(kind) => {
      let asleep = world
        .visible()
        .iter()
        .any(monster => monster.kind == kind && monster.mood is Asleep)
      let known = world.knowledge.record(kind).trait_seen || kind == Rat
      let first = if known {
        "\{monster_name(kind)}です。\{monster_trait(kind)}"
      } else {
        "初めて見る\{monster_name(kind)}です。"
      }
      let next = if asleep {
        "寝ているうちに打つと傷が2倍です。避けて通ることもできます。"
      } else if known {
        "右の欄の回数を見て、打つか下がるかを決めます。"
      } else {
        "右の欄の「倒す」と「倒される」の回数を見て、戦うか決めます。"
      }
      first + next
    }
    Potion =>
      "中身の分からない薬です。安全な時に試すと中身が分かります。危ない時の賭けに残す手もあります。"
    Scroll =>
      "中身の分からない巻物です。逃げ道になる物も、敵を呼ぶ物もあります。数字キーかクリックで調べます。"
    Pack =>
      "敵が何体もいます。広い所では囲まれます。通路に立つと、1体ずつ戦えます。"
    Closed =>
      "かぎ穴の扉です。強い敵が寝ていますが、良い物があります。先に進むために入る必要はありません。"
    Stairs =>
      "下り階段です。降りると、たいまつの油が\{@sim.stair_oil}増えます。下の階ほど敵も拾い物も強くなります。"
    Wounds =>
      "「休む」[R]とHPがもどります。ただし、休む間もたいまつの油は減ります。"
    Oil =>
      "たいまつが半分になりました。消えるとHPがもどらず、寒さで減り始めます。油は下の階にあります。"
  }
}

///|
/// Why an automatic walk stopped.
fn pause_text(world : @sim.World, pause : @sim.Pause) -> String {
  match pause {
    Newcomer(kind) =>
      "\{monster_name(kind)}が見えたので止まりました。"
    Hurt => "傷を受けたので止まりました。"
    Weapon =>
      match world.weapon_here() {
        Some(weapon) => "\{weapon_name(weapon)}を見つけました。"
        None => ""
      }
    Explored => "この階で行ける所は見終えました。"
    _ => ""
  }
}

///|
/// Why a walk or a rest cannot begin.
fn refusal(pause : @sim.Pause) -> String {
  match pause {
    Foe(kind) =>
      "\{monster_name(kind)}が見えている間は、自動では動きません。1歩ずつ進めます。"
    NoWay => "そこへ行く道は、まだ見つかっていません。"
    NoTorch =>
      "たいまつが消えているので、休んでもHPはもどりません。"
    Explored =>
      "この階で行ける所は見終えました。「階段」[V]で進めます。"
    Done => "HPは満ちています。"
    _ => ""
  }
}
