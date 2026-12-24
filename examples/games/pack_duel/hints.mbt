///|
/// The one thing worth telling the player now.
fn PackDuel::hint(self : PackDuel) -> String {
  match self.screen.current() {
    Shop => self.shop_hint()
    Fight => self.fight_hint()
    _ => ""
  }
}

///|
fn PackDuel::fight_hint(self : PackDuel) -> String {
  guard self.run.duel is Some(duel) else { return "" }
  if self.lesson {
    return "大技が来ます。「構える」[Space] を押すと、止められます。"
  }
  if duel.winner is Some(_) {
    return ""
  }
  if duel.mine.braces == 0 {
    return "構えは使い切りました。あとは道具の働き次第です。"
  }
  if duel.clock < 200 && self.run.round > 1 {
    return "構えは1戦に数回だけ。どの大技に使うかを、下の予告を見て決めます。"
  }
  "赤い大技が左の緑の枠に入ったら「構える」[Space]。早すぎると、構えが終わってしまいます。"
}

///|
fn PackDuel::shop_hint(self : PackDuel) -> String {
  let run = self.run
  if self.held_piece() is Some(piece) {
    return self.held_hint(piece)
  }
  let buyable = run.offers
    .iter()
    .any(offer => !offer.sold && offer.kind.spec().price <= run.gold)
  let first = if run.round == 1 { self.first_shop_hint(buyable) } else { "" }
  if first != "" {
    return first
  }
  let pack = self.pack_hint(buyable)
  if pack != "" {
    pack
  } else {
    self.outlook_hint(buyable)
  }
}

///|
/// What a click would do with the tool in hand.
fn PackDuel::held_hint(self : PackDuel, piece : @sim.Piece) -> String {
  let name = kind_name(piece.kind)
  match self.preview {
    Some({ attempt: { outcome: Refused(reason), .. }, .. }) => reason
    Some({ attempt: { outcome: Swapped(moved), .. }, .. }) =>
      "置くと、\{self.names(moved)}が外れます。外れた道具は手か置き場に残ります。"
    Some(_) =>
      "クリックで置きます。中央上の表で、良くなるか(緑)悪くなるか(赤)が分かります。"
    None if self.held is Some({ source: Own(_), .. }) =>
      "\{name}を持っています。袋のマスか置き場をクリック。「売る」[X] で売れます。"
    None =>
      "\{name}を持っています。袋のマスをクリックして置くと、\{piece.kind.spec().price}ゴールド払います。"
  }
}

///|
/// One step after another through the first shop, or "" when they are done.
fn PackDuel::first_shop_hint(self : PackDuel, buyable : Bool) -> String {
  let run = self.run
  let linked = run.bag.links().length() > 0
  if run.offers[0] is { kind: Whetstone, sold: false, .. } && buyable && !linked {
    "まず左端の「砥石」をクリックして持ち、剣の隣のマスをクリックします。隣の武器が強くなります。"
  } else if !linked && run.owned().iter().any(piece => piece.kind == Whetstone) {
    "砥石は、剣の上下左右に接していると効きます。袋の砥石をクリックすると、置き直せます。"
  } else if buyable {
    let done = if linked {
      "矢印がつながり、剣が強くなりました。"
    } else {
      ""
    }
    "\{done}残り\{run.gold}ゴールドで、武器か盾をもう1つ買えます。"
  } else if self.outlook.braced.wins() {
    "準備ができました。右下の「戦う」[Enter] で、見習いと戦います。"
  } else {
    ""
  }
}

///|
/// What is wrong with the pack itself, or "".
fn PackDuel::pack_hint(self : PackDuel, buyable : Bool) -> String {
  let run = self.run
  let full = run.bag.free_cells() == 0
  if run.bag.pieces.iter().all(piece => piece.kind.spec().class != Weapon) {
    "袋に武器がありません。武器を1つは入れましょう。"
  } else if (run.round == @sim.merge_since || full) &&
    self.stackable() is Some(name) {
    "\{name}が2つあります。片方を持って、もう片方に重ねると★が増えます。"
  } else if full && buyable {
    "袋がいっぱいです。「袋を広げる」か、★に重ねるか、弱い道具を売って場所を空けます。"
  } else if !full && run.shelf.iter().any(slot => slot is Some(_)) {
    "置き場の道具は戦いに出ません。袋に空きがあれば入れましょう。"
  } else {
    ""
  }
}

///|
/// Whether this pack would win, and what to do about it.
fn PackDuel::outlook_hint(self : PackDuel, buyable : Bool) -> String {
  let { still, braced, } = self.outlook
  if !braced.wins() {
    let short = seconds(braced.to_win - braced.to_lose)
    let advice = if buyable {
      "攻撃を足すか、盾か回復で長く耐えます。"
    } else {
      "並べ替えは無料です。"
    }
    "大技を全部止めても、あと\{short}秒ぶん足りません。\{advice}"
  } else if !still.wins() {
    let advice = if buyable {
      "買い足すと、もっと楽になります。"
    } else {
      "「戦う」[Enter] で始めます。"
    }
    "構えて大技を止めれば勝てる見込みです。\{advice}"
  } else if buyable {
    "構えなくても勝てる見込みです。残り\{self.run.gold}ゴールドは、次の店に持ち越せます。"
  } else {
    "準備ができました。「戦う」[Enter] で始めます。"
  }
}

///|
/// Name of a tool owned twice that could be joined.
fn PackDuel::stackable(self : PackDuel) -> String? {
  let owned = self.run.owned()
  for i, a in owned {
    for b in owned[i + 1:] {
      if self.run.can_join(a, b) {
        return Some(kind_name(a.kind))
      }
    }
  }
  None
}

///|
fn PackDuel::names(self : PackDuel, ids : Array[Int32]) -> String {
  ids
  .filter_map(id => self.run.bag.find(id))
  .map(piece => kind_name(piece.kind))
  .join("と")
}
