///|
fn kind_name(kind : @sim.Kind) -> String {
  match kind {
    Shield => "盾兵"
    Blade => "剣士"
    Archer => "弓兵"
    Spear => "槍兵"
    Shadow => "忍び"
    Cannon => "砲手"
    Flame => "炎術師"
    Healer => "癒し手"
    Hammer => "大槌"
    Crossbow => "石弓"
    Frost => "氷術師"
    Banner => "旗手"
    Warlord => "大将"
  }
}

///|
/// The name, with the stars of a unit that was merged.
fn unit_name(kind : @sim.Kind, stars : Int32) -> String {
  if stars > 1 {
    "\{kind_name(kind)} ★\{stars}"
  } else {
    kind_name(kind)
  }
}

///|
/// What it does, short enough for a shop card.
fn kind_role(kind : @sim.Kind) -> String {
  match kind {
    Shield => "前で受ける"
    Blade => "近くを斬る"
    Archer => "後ろから射る"
    Spear => "2体を貫く"
    Shadow => "敵の後ろへ飛ぶ"
    Cannon => "横一列を撃つ"
    Flame => "固まりを焼く"
    Healer => "味方を治す"
    Hammer => "周りを打つ"
    Crossbow => "大物を射抜く"
    Frost => "1体を凍らせる"
    Banner => "隣を速くする"
    Warlord => "周りを打つ"
  }
}

///|
fn kind_detail(kind : @sim.Kind) -> String {
  match kind {
    Shield =>
      "体力が多く、受けるダメージを毎回減らします。敵に近い列に置きます。"
    Blade =>
      "近い敵を続けて斬ります。盾兵の隣に置くと長く戦えます。"
    Archer =>
      "5マス先まで届きます。前に味方を置いて、後ろから撃たせます。"
    Spear =>
      "2マス先まで届き、狙った敵とそのすぐ後ろの敵を貫きます。"
    Shadow =>
      "始まると、いちばん遠い敵の隣へ飛びます。後ろの弓兵や術師を倒せます。"
    Cannon =>
      "敵がいちばん多く並んだ横の段を、まとめて撃ちます。"
    Flame =>
      "敵がいちばん固まった所を焼きます。上下左右の隣にも燃え移ります。"
    Healer => "3マス以内で、いちばん弱った味方を治します。"
    Hammer =>
      "周りの敵をまとめて打ちます。体力も多いですが、動きは遅めです。"
    Crossbow =>
      "体力がいちばん多い敵を、守りを無視して射抜きます。"
    Frost =>
      "攻撃がいちばん強い敵を凍らせ、しばらく動けなくします。"
    Banner =>
      "上下左右の隣にいる味方の攻撃を、約1.4倍の速さにします。"
    Warlord =>
      "力をためて、2マス以内の全員を打ちます。落雷を当てると止まります。"
  }
}

///|
fn bond_name(bond : @sim.Bond) -> String {
  match bond {
    Mountain => "山"
    Forest => "森"
    Harbor => "港"
    Steel => "刃"
    Shot => "弓"
    Spell => "術"
  }
}

///|
/// What the whole team gets at a level of 1 or 2.
fn bond_effect(bond : @sim.Bond, level : Int32) -> String {
  let amount = bond.amount(level)
  match bond {
    Mountain => "体力 +\{amount}%"
    Forest => "毎秒 \{amount}%回復"
    Harbor => "攻撃の速さ +\{amount}%"
    Steel => "守り +\{amount}"
    Shot => "攻撃 +\{amount}%"
    Spell => "指揮官の技 +\{amount}%"
  }
}

///|
fn theme_name(theme : @sim.Theme) -> String {
  match theme {
    Scouts => "見張り"
    Pickets => "先発隊"
    Volley => "弓の隊"
    Fire => "火の隊"
    Ambush => "忍びの隊"
    Rake => "砲の隊"
    Wall => "盾の隊"
    Frozen => "氷の隊"
    March => "旗の隊"
    Elite => "精鋭の隊"
    Final => "大将の隊"
  }
}

///|
/// What the team asks for, in terms the player can act on.
fn theme_advice(theme : @sim.Theme) -> String {
  match theme {
    Scouts =>
      "剣士と弓兵が1体ずつです。3体並べれば勝てます。"
    Pickets =>
      "前に2体、後ろに弓兵。こちらも前に盾兵か剣士、後ろに弓兵を置きます。"
    Volley =>
      "後ろに弓兵が3体。縦に固まっているので、落雷がよく当たります。"
    Fire =>
      "炎術師の火は、隣り合った兵に燃え移ります。斜めにずらして置きます。"
    Ambush =>
      "忍びは、いちばん遠い兵へ飛んできます。左端に体力の多い兵を置いて受けます。"
    Rake =>
      "砲手は、横の段をまとめて撃ちます。1つの段に何体も並べないようにします。"
    Wall =>
      "体力の多い兵が前に3体。★2の兵を増やすか、攻撃の強い兵で崩します。"
    Frozen =>
      "氷術師は、攻撃がいちばん強い兵を止めます。頼る兵を2体以上に分けます。"
    March =>
      "旗手が隣の兵を速くします。旗手の周りの落雷は、まとめて当たります。"
    Elite =>
      "忍びも術師もいます。後ろの守りと、兵の間隔の両方を確かめます。"
    Final =>
      "大将は力をためて、2マス以内を全員打ちます。ためている間に落雷を当てます。"
  }
}

///|
fn feature_title(feature : @sim.Feature) -> String {
  match feature {
    Orders => "指揮官の技「落雷」"
    Bonds => "特性"
    Slots => "隊の枠"
    Interest => "利子"
    Reroll => "引き直し"
    Advance => "前借り"
    Ward => "指揮官の技「守護」"
  }
}

///|
fn feature_text(feature : @sim.Feature) -> String {
  match feature {
    Orders =>
      "戦いの間に1回だけ、縦横3マスの敵に落雷を落とせます。ダメージを与え、敵の動きを1.5秒止めます。"
    Bonds =>
      "同じ印を持つ、違う種類の兵を2体並べると、隊の全員が強くなります。3体でさらに強くなります。同じ兵は何体いても1体と数えます。"
    Slots =>
      "金を払うと、並べられる兵が1体増えます。4体目は4金、5体目は6金、6体目は8金です。"
    Interest =>
      "戦いを始める時に持っている金5ごとに、次の収入が1増えます(上限は3)。使うか、ためるかを選べます。"
    Reroll =>
      "\{@sim.reroll_cost}金で、店の兵を5体とも入れ替えられます。3体目を探す時に使います。"
    Advance =>
      "次の収入から\{@sim.advance_gold}金を先にもらえます。合計は変わりませんが、その回は利子がつきません。強い敵の前に使います。"
    Ward =>
      "落雷の代わりに、縦横3マスの味方を守れます。体力を治し、3.5秒の間、受けるダメージを半分にします。使えるのは、どちらか1回です。"
  }
}

///|
/// Why a battle was lost and what to change, one short line each.
fn clue_text(clue : @sim.Clue) -> String {
  match clue {
    Nobody => "兵を1体も並べませんでした。"
    OpenSlots(count) =>
      "枠が\{count}つ空いていました。控えの兵も盤に置きましょう。"
    BackCut(kind) =>
      "忍びが、後ろの\{kind_name(kind)}を最初に倒しました。左端に盾兵か剣士を置くと、代わりに狙われます。"
    Burned(count) =>
      "炎術師の火が、一度に\{count}体に当たりました。上下左右に並べず、斜めにずらすと防げます。"
    Raked(count) =>
      "砲手の弾が、一度に\{count}体を抜きました。横の同じ段に並べすぎないようにします。"
    FrontFell(kind, seconds) =>
      "前の\{kind_name(kind)}が\{seconds}秒で倒れました。前に置く兵を増やすか、★を上げて長く持たせます。"
    OrderUnused =>
      "指揮官の技を使いませんでした。敵が固まった所か、構えた敵に使います。"
    TimedOut =>
      "時間切れです。攻撃の強い兵を増やしましょう。"
    Close(percent) =>
      "敵の体力は残り\{percent}%でした。置き方か、技の使い所で変わります。"
    Savings(gold) =>
      "\{gold}金を残していました。負けそうな時は、使った方が有利です。"
    Outmatched =>
      "兵の強さが足りません。同じ兵を3体そろえて★を上げましょう。"
  }
}

///|
/// A number of ticks in seconds, to one decimal.
fn seconds(ticks : Int32) -> String {
  "\{@kit.tenths(ticks / 6)}秒"
}
