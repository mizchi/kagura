///|
/// The tool a source stands for, as if it were in hand.
pub fn Run::held(self : Run, source : Source) -> Piece? {
  match source {
    Card(index) =>
      match self.offers.get(index) {
        Some(offer) if !offer.sold =>
          Some({
            id: self.next_id,
            kind: offer.kind,
            level: 1,
            x: 0,
            y: 0,
            turn: 0,
            fresh: true,
          })
        _ => None
      }
    Own(id) => self.owned().iter().find_first(piece => piece.id == id)
  }
}

///|
/// Gold missing for a card, 0 for anything already owned.
pub fn Run::shortage(self : Run, source : Source) -> Int32 {
  match source {
    Card(index) =>
      match self.offers.get(index) {
        Some(offer) => (offer.kind.spec().price - self.gold).max(0)
        None => 0
      }
    Own(_) => 0
  }
}

///|
pub fn Run::can_join(self : Run, a : Piece, b : Piece) -> Bool {
  self.round >= merge_since &&
  a.id != b.id &&
  a.kind == b.kind &&
  a.level + b.level <= max_level
}

///|
/// Two equal tools as one, in the place of the first.
fn Piece::joined(self : Piece, other : Piece) -> Piece {
  { ..self, level: self.level + other.level, fresh: false, }
}

///|
/// The tool to put down, or why it cannot be put anywhere.
fn Run::ready(self : Run, source : Source) -> Result[Piece, String] {
  guard self.held(source) is Some(held) else {
    return Err("その道具はもうありません。")
  }
  let missing = self.shortage(source)
  if missing > 0 {
    return Err("あと \{missing} ゴールド足りません。")
  }
  Ok(held)
}

///|
/// What would happen if the held tool's top left went to (x, y). The preview on
/// screen and the real placement are this same function.
pub fn Run::attempt(
  self : Run,
  source : Source,
  turn : Int32,
  x : Int32,
  y : Int32,
) -> Attempt {
  let refused = (reason : String) => {
    outcome: Refused(reason),
    bag: self.bag,
    id: -1,
  }
  let held = match self.ready(source) {
    Ok(held) => held
    Err(reason) => return refused(reason)
  }
  let piece = { ..held, x, y, turn, }
  let others = self.bag.pieces.filter(other => other.id != piece.id)
  let cells = piece.cells()
  let overlaps = (other : Piece) => {
    other.cells().iter().any(cell => cells.contains(cell))
  }
  let hit = others.filter(overlaps)
  if hit is [target] && self.can_join(piece, target) {
    let joined = target.joined(piece)
    let pieces = others.map(other => {
      if other.id == target.id {
        joined
      } else {
        other
      }
    })
    return {
      outcome: Merged(joined.level),
      bag: { ..self.bag, pieces, },
      id: target.id,
    }
  }
  if !self.bag.holds(piece) {
    return refused("袋からはみ出します。")
  }
  if hit.length() > self.room(piece) {
    return refused(
      "ほかの道具と重なります。置き場にも空きがありません。",
    )
  }
  let stay = others.filter(other => !overlaps(other))
  stay.push(piece)
  {
    outcome: if hit.is_empty() {
      Put
    } else {
      Swapped(hit.map(moved => moved.id))
    },
    bag: { ..self.bag, pieces: stay, },
    id: piece.id,
  }
}

///|
/// Free slots of the shelf once this tool has left it.
fn Run::room(self : Run, piece : Piece) -> Int32 {
  self.shelf
  .iter()
  .filter(slot => {
    match slot {
      None => true
      Some(kept) => kept.id == piece.id
    }
  })
  .count()
}

///|
/// Pay for a card or lift a piece off the shelf, once its new place is certain.
fn Run::take(self : Run, source : Source) -> Unit {
  match source {
    Card(index) => {
      let offer = self.offers[index]
      offer.sold = true
      self.gold -= offer.kind.spec().price
      self.next_id += 1
    }
    Own(id) =>
      for index, slot in self.shelf {
        if slot is Some(piece) && piece.id == id {
          self.shelf[index] = None
        }
      }
  }
}

///|
pub fn Run::place(
  self : Run,
  source : Source,
  turn : Int32,
  x : Int32,
  y : Int32,
) -> Attempt {
  let attempt = self.attempt(source, turn, x, y)
  if self.phase != Shopping || attempt.outcome is Refused(_) {
    return attempt
  }
  let before = self.bag
  self.take(source)
  if attempt.outcome is Swapped(moved) {
    for id in moved {
      self.shelve(before.find(id).unwrap())
    }
  }
  self.bag = attempt.bag
  attempt
}

///|
fn Run::shelve(self : Run, piece : Piece) -> Unit {
  if self.shelf.search(None) is Some(index) {
    self.shelf[index] = Some(piece)
  }
}

///|
/// Put the held tool in one slot of the shelf. "" when it worked.
pub fn Run::store(self : Run, source : Source, index : Int32) -> String {
  guard self.phase == Shopping else {
    return "その道具はもうありません。"
  }
  let held = match self.ready(source) {
    Ok(held) => held
    Err(reason) => return reason
  }
  let stored = match self.shelf[index] {
    None => held
    Some(kept) if kept.id == held.id => return ""
    Some(kept) if self.can_join(held, kept) => kept.joined(held)
    Some(_) => return "そこには別の道具があります。"
  }
  self.take(source)
  self.drop_from_bag(held.id)
  self.shelf[index] = Some(stored)
  ""
}

///|
fn Run::drop_from_bag(self : Run, id : Int32) -> Unit {
  self.bag = {
    ..self.bag,
    pieces: self.bag.pieces.filter(piece => piece.id != id),
  }
}

///|
/// Full price for something bought in this shop, half for the rest.
pub fn Piece::refund(self : Piece) -> Int32 {
  let price = self.kind.spec().price * self.level
  if self.fresh {
    price
  } else {
    (price + 1) / 2
  }
}

///|
pub fn Run::sell(self : Run, id : Int32) -> Bool {
  guard self.phase == Shopping && self.held(Own(id)) is Some(piece) else {
    return false
  }
  self.take(Own(id))
  self.drop_from_bag(id)
  self.gold += piece.refund()
  true
}
