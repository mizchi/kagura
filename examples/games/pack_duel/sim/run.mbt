///|
#derive(Eq, Debug)
pub(all) enum Phase {
  Shopping
  Fighting
  /// The fight is over and paid for; `last` tells how it went.
  Settled
  Champion
  Beaten
}

///|
pub struct Offer {
  kind : Kind
  /// Chosen to go with something the player owns.
  partner : Bool
  mut sold : Bool
}

///|
/// Where the tool in the player's hand comes from.
#derive(Eq, Debug)
pub(all) enum Source {
  /// A card of the shop, not paid for yet.
  Card(Int32)
  /// A piece already owned, by id.
  Own(Int32)
}

///|
/// What putting the held tool somewhere would do.
#derive(Eq, Debug)
pub(all) enum Outcome {
  /// Why it cannot be done.
  Refused(String)
  Put
  /// Joined with the same tool: its new level.
  Merged(Int32)
  /// These pieces, by id, move to the shelf to make room.
  Swapped(Array[Int32])
}

///|
pub struct Attempt {
  outcome : Outcome
  /// The pack as it would be. Unchanged when refused.
  bag : Bag
  /// The piece that would be placed or improved.
  id : Int32
}

///|
/// Which choices the shop and the ladder make. The defaults are the game; the
/// others exist to measure what each rule does.
pub(all) struct Rules {
  /// Keep one card for something that works with what the player owns.
  partner_card : Bool
  /// A loss is followed by the same rival instead of the next one.
  rematch : Bool
}

///|
pub fn Rules::standard() -> Rules {
  { partner_card: true, rematch: true, }
}

///|
pub struct Run {
  rules : Rules
  priv rng : @random.Rng
  mut phase : Phase
  /// Number of the coming fight, from 1.
  mut round : Int32
  mut wins : Int32
  mut losses : Int32
  mut gold : Int32
  mut bag : Bag
  shelf : Array[Piece?]
  mut offers : Array[Offer]
  mut free_reroll : Bool
  /// The rival of each step of the ladder.
  ladder : Array[Rival]
  mut duel : Duel?
  /// Gold paid after the last fight.
  mut earned : Int32
  /// Ladder step of every loss, in order.
  lost_to : Array[Int32]
  priv mut next_id : Int32
}

///|
pub let wins_needed : Int32 = 8

///|
pub let losses_allowed : Int32 = 3

///|
pub let shelf_size : Int32 = 5

///|
pub let offer_count : Int32 = 5

///|
let start_gold : Int32 = 6

///|
/// Paid after every fight, won or lost, so a loss never stops the next shop.
pub let income : Int32 = 6

///|
/// Added after a loss.
pub let recovery : Int32 = 3

///|
let widen_costs : Array[Int32] = [3, 4, 5]

///|
/// From this match on, equal tools can be joined.
pub let merge_since : Int32 = 3

///|
/// From this match on, the pack can be made larger.
pub let widen_since : Int32 = 2

///|
pub fn Run::new(seed : Int32, rules~ : Rules = Rules::standard()) -> Run {
  let rng = @random.Rng::new(seed)
  let run = {
    rules,
    rng,
    phase: Shopping,
    round: 1,
    wins: 0,
    losses: 0,
    gold: start_gold,
    bag: {
      columns: 3,
      rows: 3,
      pieces: [
        { id: 0, kind: Sword, level: 1, x: 1, y: 0, turn: 0, fresh: false, },
      ],
    },
    shelf: Array::make(shelf_size, None),
    offers: [],
    free_reroll: true,
    ladder: rivals().map(choices => rng.pick(choices)),
    duel: None,
    earned: 0,
    lost_to: [],
    next_id: 1,
  }
  run.stock()
  run
}

///|
/// Health of the player on this step of the ladder.
pub fn Run::max_hp(self : Run) -> Int32 {
  100 + self.step_index() * 70
}

///|
fn Run::step_index(self : Run) -> Int32 {
  let step = if self.rules.rematch { self.wins } else { self.round - 1 }
  step.min(self.ladder.length() - 1)
}

///|
pub fn Run::rival(self : Run) -> Rival {
  self.ladder[self.step_index()]
}

///|
/// Everything owned, in the pack or on the shelf.
pub fn Run::owned(self : Run) -> Array[Piece] {
  let pieces = self.bag.pieces.copy()
  for slot in self.shelf {
    if slot is Some(piece) {
      pieces.push(piece)
    }
  }
  pieces
}

///|
/// Tools first sold in this match's shop.
pub fn Run::news(self : Run) -> Array[Kind] {
  if self.round == 1 {
    []
  } else {
    goods.filter(kind => kind.spec().since == self.round)
  }
}

///|
/// Tools that would work with something owned, or improve it.
fn Run::partners(self : Run, pool : Array[Kind]) -> Array[Kind] {
  let owned = self.owned()
  pool.filter(kind => {
    owned
    .iter()
    .any(piece => {
      kind.helps(piece.kind) is Some(_) ||
      piece.kind.helps(kind) is Some(_) ||
      (
        self.round >= merge_since &&
        piece.kind == kind &&
        piece.level < max_level
      )
    })
  })
}

///|
fn Run::stock(self : Run, first~ : Bool = true) -> Unit {
  let offer = (kind : Kind, partner : Bool) => { kind, partner, sold: false, }
  if self.round == 1 && first {
    // The first shop is the same for everyone: one of each basic tool.
    self.offers = [Whetstone, Dagger, Buckler, Sword, Dagger].map(kind => {
      offer(kind, false)
    })
    return
  }
  let pool = goods.filter(kind => kind.spec().since <= self.round)
  // A new tool is always there to be tried when it is announced.
  let kinds = if first { self.news() } else { [] }
  let partners = if self.rules.partner_card { self.partners(pool) } else { [] }
  let partner = if partners.length() > 0 {
    Some(self.rng.pick(partners))
  } else {
    None
  }
  let seats = if partner is Some(_) { offer_count - 1 } else { offer_count }
  while kinds.length() < seats {
    // Three of a kind would leave little to choose from.
    let kind = self.rng.pick(pool)
    let same = kinds.iter().filter(other => other == kind).count() +
      (partner == Some(kind)).to_int()
    if same < 2 {
      kinds.push(kind)
    }
  }
  self.offers = kinds.map(kind => offer(kind, false))
  if partner is Some(kind) {
    self.offers.push(offer(kind, true))
  }
}

///|
pub fn Run::reroll_cost(self : Run) -> Int32 {
  if self.free_reroll {
    0
  } else {
    1
  }
}

///|
/// Why the shop cannot be redrawn, or "".
pub fn Run::reroll_problem(self : Run) -> String {
  if self.gold < self.reroll_cost() {
    "引き直すゴールドがありません。"
  } else {
    ""
  }
}

///|
pub fn Run::reroll(self : Run) -> Bool {
  guard self.phase == Shopping && self.reroll_problem() == "" else {
    return false
  }
  self.gold -= self.reroll_cost()
  self.free_reroll = false
  self.stock(first=false)
  true
}

///|
/// Price of the next enlargement, or None at full size.
pub fn Run::widen_cost(self : Run) -> Int32? {
  let done = self.bag.columns - 3 + (self.bag.rows - 3)
  widen_costs.get(done)
}

///|
/// The pack after one enlargement: a column, a row, then a column.
pub fn Run::widened(self : Run) -> (Int32, Int32) {
  let { columns, rows, .. } = self.bag
  if columns > rows {
    (columns, rows + 1)
  } else {
    (columns + 1, rows)
  }
}

///|
pub fn Run::widen_problem(self : Run) -> String {
  match self.widen_cost() {
    None => "袋はもう最大です。"
    Some(_) if self.round < widen_since =>
      "袋は2戦目から広げられます。"
    Some(cost) if self.gold < cost =>
      "袋を広げるには、あと \{cost - self.gold} ゴールド必要です。"
    _ => ""
  }
}

///|
pub fn Run::widen(self : Run) -> Bool {
  guard self.phase == Shopping &&
    self.widen_problem() == "" &&
    self.widen_cost() is Some(cost) else {
    return false
  }
  self.gold -= cost
  let (columns, rows) = self.widened()
  self.bag = { ..self.bag, columns, rows, }
  true
}

///|
/// The next fight without a brace, and with every brace in time.
pub struct Outlook {
  still : Forecast
  braced : Forecast
}

///|
/// How a pack would do against the next rival.
pub fn Run::outlook(self : Run, bag : Bag) -> Outlook {
  let rival = self.rival()
  let against = (braced : Bool) => {
    forecast(bag, self.max_hp(), rival.bag, rival.hp, braced~)
  }
  { still: against(false), braced: against(true), }
}

///|
pub fn Run::fight(self : Run) -> Duel {
  let rival = self.rival()
  let duel = Duel::new(self.bag, self.max_hp(), rival.bag, rival.hp)
  self.duel = Some(duel)
  self.phase = Fighting
  duel
}

///|
/// Count the finished fight and pay for it.
pub fn Run::settle(self : Run) -> Unit {
  guard self.phase == Fighting &&
    self.duel is Some(duel) &&
    duel.winner is Some(winner) else {
    return
  }
  self.earned = income
  if winner == Mine {
    self.wins += 1
  } else {
    self.lost_to.push(self.step_index())
    self.losses += 1
    self.earned += recovery
  }
  self.gold += self.earned
  self.phase = if self.losses >= losses_allowed {
    Beaten
  } else if self.wins >= wins_needed {
    Champion
  } else {
    Settled
  }
}

///|
pub fn Run::next_shop(self : Run) -> Unit {
  guard self.phase == Settled else { return }
  self.round += 1
  self.phase = Shopping
  self.duel = None
  self.free_reroll = true
  self.bag = {
    ..self.bag,
    pieces: self.bag.pieces.map(piece => { ..piece, fresh: false, }),
  }
  for index, slot in self.shelf {
    if slot is Some(piece) {
      self.shelf[index] = Some({ ..piece, fresh: false, })
    }
  }
  self.stock()
}
