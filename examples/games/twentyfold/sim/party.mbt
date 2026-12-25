///|
/// A hired hero, on the board or on the bench.
#derive(Debug, ToJson, FromJson)
pub struct Hero {
  id : Int32
  kind : Int32
  mut stars : Int32
  /// Its cell on our half of the board, or -1 when it waits on the bench.
  mut cell : Int32
  /// Its seat on the bench, or -1 when it stands on the board.
  mut seat : Int32
  items : Array[Int32]
}

///|
pub let bench : Int32 = 8

///|
pub let shop_size : Int32 = 5

///|
pub let reroll_price : Int32 = 2

///|
pub let lesson_price : Int32 = 4

///|
pub let lesson_xp : Int32 = 4

///|
pub let first_rank : Int32 = 3

///|
pub let last_rank : Int32 = 9

///|
/// Experience from each rank to the next, starting at the first rank.
let rank_xp : Array[Int32] = [4, 8, 14, 22, 34, 50]

///|
/// Chance in percent of each price in the shop, by rank from the first.
let odds : Array[Array[Int32]] = [
  [75, 25, 0, 0, 0],
  [55, 30, 15, 0, 0],
  [42, 34, 22, 2, 0],
  [28, 38, 28, 6, 0],
  [18, 30, 36, 15, 1],
  [12, 22, 34, 27, 5],
  [8, 14, 26, 36, 16],
]

///|
/// What selling gives back: everything that was paid, less a little once it
/// has been raised.
pub fn worth(kind : Int32, stars : Int32) -> Int32 {
  let tier = roster[kind].tier
  match stars {
    1 => tier
    2 => tier * 3 - 1
    _ => tier * 9 - 2
  }
}

///|
/// Odds in percent for each price right now.
pub fn Run::odds(self : Run) -> Array[Int32] {
  let rank = if self.has(spy_map) {
    (self.rank + 1).min(last_rank)
  } else {
    self.rank
  }
  odds[rank - first_rank]
}

///|
/// Experience needed for the next rank, or None at the last one.
pub fn Run::next_rank(self : Run) -> Int32? {
  if self.rank >= last_rank {
    None
  } else {
    Some(rank_xp[self.rank - first_rank])
  }
}

///|
/// How many heroes may stand on the board.
pub fn Run::limit(self : Run) -> Int32 {
  let mut limit = self.rank
  if self.has(small_crown) {
    limit += 1
  }
  for hero in self.party {
    if hero.cell >= 0 && hero.items.contains(royal_crown) {
      limit += 1
    }
  }
  limit
}

///|
pub fn Run::fielded(self : Run) -> Array[Hero] {
  self.party.filter(hero => hero.cell >= 0)
}

///|
pub fn Run::hero(self : Run, id : Int32) -> Hero? {
  self.party.iter().find_first(hero => hero.id == id)
}

///|
pub fn Run::on_cell(self : Run, cell : Int32) -> Hero? {
  self.party.iter().find_first(hero => hero.cell == cell && cell >= 0)
}

///|
pub fn Run::on_seat(self : Run, seat : Int32) -> Hero? {
  self.party.iter().find_first(hero => hero.seat == seat && seat >= 0)
}

///|
fn Run::free_seat(self : Run) -> Int32? {
  for seat in 0..<bench {
    if self.on_seat(seat) is None {
      return Some(seat)
    }
  }
  None
}

///|
/// Different heroes of each trait on the board.
pub fn Run::counts(self : Run) -> Array[Int32] {
  count_traits(self.fielded().map(hero => hero.kind))
}

///|
/// Cell a newcomer would take: fighters in front, archers behind.
fn Run::post_for(self : Run, kind : Int32) -> Int32? {
  let nature = roster[kind]
  let order = if nature.range >= 3 { [0, 1, 2, 3] } else { [3, 2, 1, 0] }
  for column in order {
    for row in [2, 1, 3, 0, 4] {
      let cell = cell_at(column, row)
      if self.on_cell(cell) is None {
        return Some(cell)
      }
    }
  }
  None
}

///|
/// Copies of this kind at this many stars.
pub fn Run::copies(self : Run, kind : Int32, stars : Int32) -> Int32 {
  self.party.filter(hero => hero.kind == kind && hero.stars == stars).length()
}

///|
/// Whether a hero of this kind could join: there is room, or it completes a
/// set of three.
fn Run::fits(self : Run, kind : Int32) -> Bool {
  self.fielded().length() < self.limit() ||
  self.free_seat() is Some(_) ||
  self.copies(kind, 1) >= 2
}

///|
/// Add a hero, on the board while there is room. Three alike become one with
/// one more star.
fn Run::enlist(self : Run, kind : Int32, stars : Int32) -> Unit {
  let hero = { id: self.next_id, kind, stars, cell: -1, seat: -1, items: [], }
  self.next_id += 1
  if self.fielded().length() < self.limit() && self.post_for(kind) is Some(cell) {
    hero.cell = cell
  } else if self.free_seat() is Some(seat) {
    hero.seat = seat
  }
  self.party.push(hero)
  self.join_three(kind, stars)
}

///|
/// Join three alike. The one on the board keeps its place, and what the others
/// held goes to it or back into the bag.
fn Run::join_three(self : Run, kind : Int32, stars : Int32) -> Unit {
  let alike = self.party.filter(hero => hero.kind == kind && hero.stars == stars)
  if stars >= 3 || alike.length() < 3 {
    return
  }
  alike.sort_by((a, b) => (b.cell >= 0).to_int() - (a.cell >= 0).to_int())
  let kept = alike[0]
  kept.stars += 1
  for other in alike.iter().drop(1).take(2) {
    for item in other.items {
      if kept.items.length() < attunement {
        kept.items.push(item)
      } else {
        self.bag.push(item)
      }
    }
    self.party.retain(hero => hero.id != other.id)
  }
  self.news.push(Raised(kept.id))
  if self.has(twin_mirror) {
    self.gold += 4
  }
  self.join_three(kind, kept.stars)
}

///|
/// Whether this shop slot can be bought now.
pub fn Run::can_buy(self : Run, slot : Int32) -> Bool {
  slot < self.shop.length() &&
  self.shop[slot] >= 0 &&
  self.gold >= roster[self.shop[slot]].tier &&
  self.fits(self.shop[slot])
}

///|
pub fn Run::buy(self : Run, slot : Int32) -> Bool {
  if !self.can_buy(slot) {
    return false
  }
  let kind = self.shop[slot]
  self.gold -= roster[kind].tier
  self.shop[slot] = -1
  self.enlist(kind, 1)
  true
}

///|
fn Run::fill_shop(self : Run) -> Unit {
  let rng = self.rng()
  let odds = self.odds()
  self.shop.clear()
  let size = shop_size + (if self.has(marked_cards) { 1 } else { 0 })
  for _ in 0..<size {
    let tier = rng.weighted(odds) + 1
    // Heroes who cannot be raised any more stop coming.
    let choices : Array[Int32] = []
    for kind in 0..<hero_count {
      if roster[kind].tier == tier && self.copies(kind, 3) == 0 {
        choices.push(kind)
      }
    }
    self.shop.push(if choices.length() == 0 { -1 } else { rng.pick(choices) })
  }
}

///|
pub fn Run::can_reroll(self : Run) -> Bool {
  self.free_rolls > 0 || self.gold >= reroll_price
}

///|
pub fn Run::reroll(self : Run) -> Bool {
  if !self.can_reroll() {
    return false
  }
  if self.free_rolls > 0 {
    self.free_rolls -= 1
  } else {
    self.gold -= reroll_price
  }
  self.fill_shop()
  true
}

///|
/// Keep the present faces for the next battle, or let them go.
pub fn Run::hold(self : Run) -> Unit {
  self.held = !self.held
}

///|
pub fn Run::can_learn(self : Run) -> Bool {
  self.gold >= lesson_price && self.rank < last_rank
}

///|
/// Pay for experience.
pub fn Run::learn(self : Run) -> Bool {
  if !self.can_learn() {
    return false
  }
  self.gold -= lesson_price
  self.gain_xp(lesson_xp)
  true
}

///|
fn Run::gain_xp(self : Run, amount : Int32) -> Unit {
  self.xp += amount
  while self.next_rank() is Some(need) && self.xp >= need {
    self.xp -= need
    self.rank += 1
    self.news.push(RankedUp(self.rank))
  }
  if self.rank >= last_rank {
    self.xp = 0
  }
}

///|
/// Let a hero go. What it held returns to the bag.
pub fn Run::sell(self : Run, id : Int32) -> Bool {
  guard self.hero(id) is Some(hero) else { return false }
  self.gold += worth(hero.kind, hero.stars)
  for item in hero.items {
    self.bag.push(item)
  }
  self.party.retain(other => other.id != id)
  true
}

///|
/// Move a hero to a cell of our half, trading places with whoever stands there.
pub fn Run::station(self : Run, id : Int32, cell : Int32) -> Bool {
  guard self.hero(id) is Some(hero) else { return false }
  if cell < 0 || cell >= cells || place_of(cell).0 >= half || hero.cell == cell {
    return false
  }
  match self.on_cell(cell) {
    Some(other) => {
      other.cell = hero.cell
      other.seat = hero.seat
    }
    None =>
      if hero.cell < 0 && self.fielded().length() >= self.limit() {
        return false
      }
  }
  hero.cell = cell
  hero.seat = -1
  true
}

///|
/// Move a hero to a seat on the bench, trading places if it is taken.
pub fn Run::seat(self : Run, id : Int32, seat : Int32) -> Bool {
  guard self.hero(id) is Some(hero) else { return false }
  if seat < 0 || seat >= bench || hero.seat == seat {
    return false
  }
  if self.on_seat(seat) is Some(other) {
    other.cell = hero.cell
    other.seat = hero.seat
  }
  hero.cell = -1
  hero.seat = seat
  true
}

///|
/// What a hero would hold after taking an item from the bag: the slot it goes
/// to and what it becomes there, or None when there is no room.
pub fn Run::fitting(self : Run, id : Int32, item : Int32) -> (Int32, Int32)? {
  guard self.hero(id) is Some(hero) else { return None }
  for slot, held in hero.items {
    if combine(held, item) is Some(made) {
      return Some((slot, made))
    }
  }
  if hero.items.length() < attunement {
    Some((hero.items.length(), item))
  } else {
    None
  }
}

///|
/// Give a hero something from the bag. Two runes join into a magic item.
pub fn Run::equip(self : Run, id : Int32, index : Int32) -> Bool {
  if index < 0 || index >= self.bag.length() {
    return false
  }
  guard self.fitting(id, self.bag[index]) is Some((slot, made)) else {
    return false
  }
  guard self.hero(id) is Some(hero) else { return false }
  let item = self.bag.remove(index)
  if slot == hero.items.length() {
    hero.items.push(item)
  } else {
    hero.items[slot] = made
    self.news.push(Forged(made))
  }
  true
}

///|
/// Take something back from a hero.
pub fn Run::unequip(self : Run, id : Int32, slot : Int32) -> Bool {
  guard self.hero(id) is Some(hero) else { return false }
  if slot < 0 || slot >= hero.items.length() {
    return false
  }
  self.bag.push(hero.items.remove(slot))
  true
}

///|
/// Fill free places from the bench, strongest first, and send back anyone over
/// the limit.
pub fn Run::muster(self : Run) -> Unit {
  while self.fielded().length() > self.limit() {
    let field = self.fielded()
    field.sort_by((a, b) => worth(a.kind, a.stars) - worth(b.kind, b.stars))
    match self.free_seat() {
      Some(seat) => {
        field[0].cell = -1
        field[0].seat = seat
      }
      None => self.sell(field[0].id) |> ignore
    }
  }
  while self.fielded().length() < self.limit() {
    let waiting = self.party.filter(hero => hero.cell < 0)
    if waiting.length() == 0 {
      return
    }
    waiting.sort_by((a, b) => worth(b.kind, b.stars) - worth(a.kind, a.stars))
    guard self.post_for(waiting[0].kind) is Some(cell) else { return }
    waiting[0].seat = -1
    waiting[0].cell = cell
  }
}
