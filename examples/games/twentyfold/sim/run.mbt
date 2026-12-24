///|
/// One of the backers offered at the start: a relic and the first two heroes.
#derive(Debug, ToJson, FromJson)
pub struct Patron {
  relic : Int32
  heroes : Array[Int32]
}

///|
/// Something to choose from, and how many more may be taken.
#derive(Debug, ToJson, FromJson)
pub struct Spoil {
  title : String
  offers : Array[Prize]
  mut picks : Int32
}

///|
/// Something on the merchant's cloth.
#derive(Debug, ToJson, FromJson)
pub struct Ware {
  prize : Prize
  price : Int32
}

///|
/// How a choice at an event went.
#derive(Debug, ToJson, FromJson)
pub struct Tale {
  happening : Int32
  choice : Int32
  roll : Roll?
  success : Bool
  gains : Array[Prize]
}

///|
/// What the run waits for.
#derive(Debug, ToJson, FromJson)
pub enum Stage {
  Embark(Array[Patron])
  /// The map: pick where to go.
  Road
  /// The board and the shop, before a battle.
  Prepare(Encounter)
  Spoils(Array[Spoil])
  Camp
  Happen(Int32)
  Told(Tale)
  Trade(Array[Ware])
  Ended(Bool)
}

///|
/// Small things worth a sound or a flash. The view empties the list.
#derive(Debug, ToJson, FromJson)
pub(all) enum News {
  Raised(Int32)
  RankedUp(Int32)
  Forged(Int32)
}

///|
/// How the last battle ended, for the summary after it.
#derive(Debug, ToJson, FromJson)
pub struct Report {
  won : Bool
  encounter : String
  place : Place
  /// Gold: every battle, interest, victory and the human trait.
  wage : Int32
  interest : Int32
  bonus : Int32
  lost_fate : Int32
}

///|
#derive(Debug, ToJson, FromJson)
pub struct Run {
  seed : Int32
  difficulty : Int32
  mut draws : Int32
  mut stage : Stage
  mut floor : Int32
  mut nodes : Array[Node]
  /// The node where the party is, or -1 at the entrance.
  mut at : Int32
  trail : Array[Int32]
  mut fate : Int32
  mut gold : Int32
  mut rank : Int32
  mut xp : Int32
  mut inspiration : Int32
  /// Percent of extra hit points gathered on the way.
  mut heart : Int32
  mut next_id : Int32
  party : Array[Hero]
  /// Runes and magic items nobody holds.
  bag : Array[Int32]
  relics : Array[Int32]
  shop : Array[Int32]
  mut held : Bool
  mut free_rolls : Int32
  mut wins : Int32
  mut losses : Int32
  mut felled : Int32
  mut last_foe : String
  mut report : Report?
  news : Array[News]
}

///|
pub let first_fate : Int32 = 20

///|
pub let first_gold : Int32 = 6

///|
pub fn Run::new(seed : Int32, difficulty~ : Int32 = 1) -> Run {
  let run = {
    seed,
    difficulty: difficulty.max(0).min(difficulty_names.length() - 1),
    draws: 0,
    stage: Road,
    floor: 0,
    nodes: [],
    at: -1,
    trail: [],
    fate: first_fate,
    gold: first_gold,
    rank: first_rank,
    xp: 0,
    inspiration: 1,
    heart: 0,
    next_id: 1,
    party: [],
    bag: [],
    relics: [],
    shop: [],
    held: false,
    free_rolls: 0,
    wins: 0,
    losses: 0,
    felled: 0,
    last_foe: "",
    report: None,
    news: [],
  }
  run.nodes = chart(run.rng(), 0)
  run.stage = Embark(run.patrons())
  run
}

///|
/// A generator of its own for every question asked of chance, so a saved run
/// goes on exactly as it would have.
fn Run::rng(self : Run) -> @random.Rng {
  self.draws += 1
  @random.Rng::new(self.seed ^ (self.draws * 0x5bd1e995))
}

///|
pub fn Run::has(self : Run, relic : Int32) -> Bool {
  self.relics.contains(relic)
}

///|
pub fn Run::most_inspiration(self : Run) -> Int32 {
  if self.has(divine_dice) {
    4
  } else {
    3
  }
}

///|
fn Run::new_relics(
  self : Run,
  rng : @random.Rng,
  count : Int32,
) -> Array[Int32] {
  let left : Array[Int32] = []
  for relic in 0..<relics.length() {
    if !self.has(relic) {
      left.push(relic)
    }
  }
  rng.shuffle(left)
  left.iter().take(count).collect()
}

///|
/// Three backers, each with two first heroes who share a trait.
fn Run::patrons(self : Run) -> Array[Patron] {
  let rng = self.rng()
  let pairs : Array[Array[Int32]] = []
  for a in 0..<hero_count {
    for b in 0..<hero_count {
      if roster[a].tier == 1 &&
        ((roster[b].tier == 1 && a < b) || roster[b].tier == 2) &&
        roster[a].traits.iter().any(item => roster[b].traits.contains(item)) {
        pairs.push([a, b])
      }
    }
  }
  rng.shuffle(pairs)
  let patrons : Array[Patron] = []
  let seen : Array[Int32] = []
  let gifts = self.new_relics(rng, 3)
  for pair in pairs {
    if patrons.length() < 3 && !pair.iter().any(kind => seen.contains(kind)) {
      patrons.push({ relic: gifts[patrons.length()], heroes: pair, })
      seen.append(pair)
    }
  }
  patrons
}

///|
pub fn Run::embark(self : Run, index : Int32) -> Unit {
  guard self.stage is Embark(patrons) && index >= 0 && index < patrons.length() else {
    return
  }
  self.receive(Relic(patrons[index].relic)) |> ignore
  for kind in patrons[index].heroes {
    self.enlist(kind, 1)
  }
  self.stage = Road
}

///|
/// Nodes the party can walk to from here.
pub fn Run::paths(self : Run) -> Array[Int32] {
  if !(self.stage is Road) {
    []
  } else if self.at < 0 {
    let first : Array[Int32] = []
    for index, node in self.nodes {
      if node.row == 0 {
        first.push(index)
      }
    }
    first
  } else {
    self.nodes[self.at].next
  }
}

///|
pub fn Run::visit(self : Run, index : Int32) -> Bool {
  if !self.paths().contains(index) {
    return false
  }
  self.at = index
  self.trail.push(index)
  self.report = None
  let node = self.nodes[index]
  match node.place {
    Fight | Elite | Boss => {
      let foes = encounter(
        self.rng(),
        self.floor,
        node.row,
        node.place,
        self.difficulty,
        self.last_foe,
      )
      self.last_foe = foes.name
      self.prepare(foes)
    }
    Treasure => {
      let rng = self.rng()
      let relic = self.new_relics(rng, 1)
      let offers : Array[Prize] = [
        Item(rng.range(rune_count, items.length() - 1)),
        ..relic.map(one => Prize::Relic(one)),
        Gold(8 + self.floor * 4),
        Fate(5),
      ]
      self.stage = Spoils([
        {
          title: "宝の部屋",
          offers,
          picks: if self.has(bone_key) {
            2
          } else {
            1
          },
        },
      ])
    }
    Camp => self.stage = Camp
    Event => self.stage = Happen(self.rng().below(happenings.length()))
    Merchant => self.stage = Trade(self.wares())
  }
  true
}

///|
fn Run::prepare(self : Run, foes : Encounter) -> Unit {
  self.stage = Prepare(foes)
  self.free_rolls = if self.has(contract) { 1 } else { 0 }
  if !self.held || self.shop.is_empty() {
    self.fill_shop()
  }
  self.held = false
}

///|
fn Run::wares(self : Run) -> Array[Ware] {
  let rng = self.rng()
  let wares : Array[Ware] = []
  let runes = [0, 1, 2, 3, 4, 5]
  rng.shuffle(runes)
  for rune in runes.iter().take(3) {
    wares.push({ prize: Item(rune), price: 5, })
  }
  let first = rng.range(rune_count, items.length() - 1)
  wares.push({ prize: Item(first), price: 11, })
  for relic in self.new_relics(rng, 2) {
    wares.push({ prize: Relic(relic), price: 14 + rng.below(3), })
  }
  wares.push({ prize: Fate(4), price: 5, })
  wares.push({ prize: Inspiration(1), price: 4, })
  wares
}

///|
/// Buy from the merchant.
pub fn Run::trade(self : Run, index : Int32) -> Bool {
  guard self.stage is Trade(wares) && index >= 0 && index < wares.length() else {
    return false
  }
  let ware = wares[index]
  if self.gold < ware.price {
    return false
  }
  self.gold -= ware.price
  self.receive(ware.prize) |> ignore
  wares.remove(index) |> ignore
  true
}

///|
/// Leave the merchant, the camp or a story, and look at the map again.
pub fn Run::leave(self : Run) -> Unit {
  match self.stage {
    Trade(_) | Told(_) | Camp => self.stage = Road
    Spoils(_) => self.skip()
    _ => ()
  }
}

///|
/// Hand something over. Returns what it turned out to be.
fn Run::receive(self : Run, prize : Prize) -> Prize {
  match prize {
    Gold(n) => {
      let n = n.max(0 - self.gold)
      self.gold += n
      Gold(n)
    }
    Xp(n) => {
      self.gain_xp(n)
      prize
    }
    Fate(n) => {
      // Only battles end a run.
      let n = n.max(1 - self.fate)
      self.fate += n
      Fate(n)
    }
    Inspiration(n) => {
      self.inspiration = (self.inspiration + n)
        .max(0)
        .min(self.most_inspiration())
      prize
    }
    Heart(n) => {
      self.heart += n
      prize
    }
    Item(item) => {
      self.bag.push(item)
      prize
    }
    Relic(relic) => {
      if !self.has(relic) {
        self.relics.push(relic)
      }
      prize
    }
    Recruit(kind, stars) =>
      if self.fits(kind) || (stars > 1 && self.free_seat() is Some(_)) {
        self.enlist(kind, stars)
        prize
      } else {
        // Nobody can be taken along, so the hero pays for the trouble.
        self.receive(Gold(worth(kind, stars)))
      }
    AnyRune => self.receive(Item(self.rng().below(rune_count)))
    AnyItem =>
      self.receive(Item(self.rng().range(rune_count, items.length() - 1)))
    AnyRelic =>
      match self.new_relics(self.rng(), 1) {
        [relic] => self.receive(Relic(relic))
        _ => self.receive(Gold(12))
      }
    AnyHero(tier) => {
      let choices : Array[Int32] = []
      for kind in 0..<hero_count {
        if roster[kind].tier == tier {
          choices.push(kind)
        }
      }
      self.receive(Recruit(self.rng().pick(choices), 1))
    }
  }
}

///|
pub let camp_fate : Int32 = 6

///|
pub let camp_xp : Int32 = 8

///|
/// What the three ways to spend an evening at the fire give.
pub fn Run::evenings(self : Run) -> Array[(String, String, Prize)] {
  [
    ("休む", "傷を手当てして眠る", Fate(camp_fate)),
    ("鍛える", "たがいに稽古をつける", Xp(camp_xp)),
    (
      "語らう",
      "夢を語りあう(いま\{self.inspiration}/\{self.most_inspiration()})",
      Inspiration(2),
    ),
  ]
}

///|
pub fn Run::spend_evening(self : Run, index : Int32) -> Bool {
  guard self.stage is Camp && index >= 0 && index < 3 else { return false }
  self.receive(self.evenings()[index].2) |> ignore
  self.stage = Road
  true
}

///|
/// What the party adds to a check: 2 for every different hero on the board who
/// is good at it.
pub fn Run::knack(self : Run, ability : Ability) -> Int32 {
  let seen : Array[Int32] = []
  for hero in self.fielded() {
    if !seen.contains(hero.kind) &&
      ability
      .experts()
      .iter()
      .any(item => roster[hero.kind].traits.contains(item)) {
      seen.push(hero.kind)
    }
  }
  (seen.length() * 2).min(8)
}

///|
/// Do something at an event. Inspiration rolls twice and keeps the better.
pub fn Run::choose(self : Run, index : Int32, inspired~ : Bool = false) -> Bool {
  guard self.stage is Happen(event) &&
    index >= 0 &&
    index < happenings[event].choices.length() else {
    return false
  }
  let choice = happenings[event].choices[index]
  if !self.affords(choice) || (inspired && self.inspiration <= 0) {
    return false
  }
  let gains = choice.toll.map(prize => self.receive(prize))
  let roll = match choice.check {
    Some((ability, against)) => {
      if inspired {
        self.inspiration -= 1
      }
      let edge = if inspired { Edge::Advantage } else { Flat }
      Some(roll_d20(self.rng(), self.knack(ability), against, edge~))
    }
    None => None
  }
  let success = roll is None || roll is Some({ success: true, .. })
  let handed = if success { choice.good } else { choice.bad }
  for prize in handed {
    gains.push(self.receive(prize))
  }
  self.stage = Told({ happening: event, choice: index, roll, success, gains, })
  true
}

///|
/// Whether the party can pay what a choice costs.
pub fn Run::affords(self : Run, choice : Choice) -> Bool {
  choice.toll
  .iter()
  .all(prize => {
    match prize {
      Gold(n) => self.gold + n >= 0
      Fate(n) => self.fate + n > 0
      _ => true
    }
  })
}

///|
/// Our side as it stands.
pub fn Run::force(self : Run) -> Force {
  {
    posts: self
    .fielded()
    .map(hero => {
      kind: hero.kind,
      stars: hero.stars,
      cell: hero.cell,
      items: hero.items,
    }),
    relics: self.relics,
    health: self.heart,
    damage: 0,
  }
}

///|
/// Whether a battle can begin: at least one hero has to be able to fight.
pub fn Run::ready(self : Run) -> Bool {
  self.stage is Prepare(_) && !self.party.is_empty()
}

///|
/// Begin the battle that waits. The run itself changes only when it is over.
pub fn Run::begin(self : Run) -> Battle? {
  guard self.stage is Prepare(foes) && self.ready() else { return None }
  self.muster()
  Some(
    Battle::new(
      self.force(),
      foes.force(),
      seed=self.seed * 31 + self.draws * 7919,
    ),
  )
}

///|
/// Spend a point of inspiration in the middle of a battle.
pub fn Run::inspire(self : Run, battle : Battle) -> Bool {
  if self.inspiration <= 0 || battle.outcome is Some(_) {
    return false
  }
  self.inspiration -= 1
  battle.inspire(Ours)
  true
}

///|
/// Fate lost with this battle, given how many foes are left.
fn Run::price_of_defeat(self : Run, left : Int32) -> Int32 {
  2 + self.floor + left.min(6)
}

///|
pub fn Run::interest(self : Run) -> Int32 {
  (self.gold / 10).min(if self.has(gold_pot) { 8 } else { 5 })
}

///|
/// Settle a finished battle: fate, wages, experience, and what to choose from.
pub fn Run::conclude(self : Run, battle : Battle) -> Unit {
  guard self.stage is Prepare(foes) && battle.outcome is Some(outcome) else {
    return
  }
  let won = outcome == Won
  let interest = self.interest()
  let bonus = if won {
    1 + Human.amount(Human.level(self.counts()[Human.index()]))
  } else {
    0
  }
  let mut standing = 0
  for fighter in battle.fighters {
    if fighter.side == Theirs {
      if !fighter.alive() {
        self.felled += 1
      } else if !fighter.summoned {
        standing += 1
      }
    }
  }
  let lost = if won { 0 } else { self.price_of_defeat(standing) }
  let wage = 5
  self.gold += wage + interest + bonus
  self.fate -= lost
  self.draws += 1
  self.report = Some({
    won,
    encounter: foes.name,
    place: foes.place,
    wage,
    interest,
    bonus,
    lost_fate: lost,
  })
  self.gain_xp(2 + (if self.has(sage_stone) { 2 } else { 0 }))
  if won {
    self.wins += 1
    if self.has(dragon_heart) {
      self.heart += 2
    }
    if self.has(potion_crate) {
      self.fate += 1
    }
    let spoils = self.spoils(foes.place)
    if spoils.is_empty() {
      // The last boss leaves nothing but the way out.
      self.go_on()
    } else {
      self.stage = Spoils(spoils)
    }
  } else {
    self.losses += 1
    if self.fate <= 0 {
      self.fate = 0
      self.stage = Ended(false)
    } else if foes.place == Boss {
      // The way on is through the boss.
      self.prepare(foes)
    } else {
      self.stage = Road
    }
  }
}

///|
/// What can be chosen after a victory.
fn Run::spoils(self : Run, place : Place) -> Array[Spoil] {
  let rng = self.rng()
  let runes = () => {
    let all = [0, 1, 2, 3, 4, 5]
    rng.shuffle(all)
    all.iter().take(3).map(rune => Prize::Item(rune)).collect()
  }
  let relic_choice = () => {
    self.new_relics(rng, 3).map(relic => Prize::Relic(relic))
  }
  match place {
    Elite =>
      [
        { title: "強敵の宝", offers: relic_choice(), picks: 1, },
        {
          title: "ルーン",
          offers: runes(),
          picks: if self.has(anvil) {
            2
          } else {
            1
          },
        },
      ]
    Boss =>
      if self.floor == floors - 1 {
        []
      } else {
        [
          { title: "主の宝", offers: relic_choice(), picks: 1, },
          { title: "ルーン", offers: runes(), picks: 2, },
        ]
      }
    _ => {
      let rune = rng.below(rune_count)
      let tier = (rng.weighted(self.odds()) + 1).max(1)
      let choices : Array[Int32] = []
      for kind in 0..<hero_count {
        if roster[kind].tier == tier {
          choices.push(kind)
        }
      }
      let extra : Array[Prize] = [
        Gold(4 + self.floor),
        Xp(4 + self.floor * 2),
        Fate(2),
        Recruit(rng.pick(choices), 1),
      ]
      rng.shuffle(extra)
      [
        {
          title: "戦いの報酬",
          offers: [Item(rune), extra[0], extra[1]],
          picks: 1,
        },
      ]
    }
  }
}

///|
/// Take one of the offers in front.
pub fn Run::take(self : Run, index : Int32) -> Bool {
  guard self.stage is Spoils(queue) &&
    queue is [front, ..] &&
    index >= 0 &&
    index < front.offers.length() else {
    return false
  }
  self.receive(front.offers.remove(index)) |> ignore
  front.picks -= 1
  if front.picks <= 0 || front.offers.is_empty() {
    self.skip()
  }
  true
}

///|
/// Leave the offers in front and go on.
pub fn Run::skip(self : Run) -> Unit {
  guard self.stage is Spoils(queue) else { return }
  if queue.length() > 0 {
    queue.remove(0) |> ignore
  }
  if queue.is_empty() {
    self.go_on()
  }
}

///|
/// Back to the map, or down the stairs once the boss is beaten.
fn Run::go_on(self : Run) -> Unit {
  if self.at < 0 || self.nodes[self.at].place != Boss {
    self.stage = Road
    return
  }
  if self.floor >= floors - 1 {
    self.stage = Ended(true)
    return
  }
  self.floor += 1
  self.nodes = chart(self.rng(), self.floor)
  self.at = -1
  self.trail.clear()
  self.fate += 3
  if self.has(travel_lamp) {
    self.fate += 5
  }
  if self.has(divine_dice) {
    self.receive(Inspiration(1)) |> ignore
  }
  self.stage = Road
}

///|
/// Steps taken in all, for the summary: 0 to 24.
pub fn Run::progress(self : Run) -> Int32 {
  if self.stage is Ended(true) {
    floors * depth
  } else {
    self.floor * depth + (if self.at < 0 { 0 } else { self.nodes[self.at].row })
  }
}

///|
pub fn Run::save(self : Run) -> String {
  ToJson::to_json(self).stringify()
}

///|
/// A saved run, or None when the text is not one.
pub fn Run::restore(text : String) -> Run? {
  try {
    let run : Run = @json.from_json(@json.parse(text))
    let sound = run.party
      .iter()
      .all(hero => {
        hero.kind >= 0 &&
        hero.kind < hero_count &&
        hero.items.iter().all(item => item >= 0 && item < items.length())
      }) &&
      run.relics.iter().all(relic => relic >= 0 && relic < relics.length()) &&
      run.floor >= 0 &&
      run.floor < floors &&
      run.at < run.nodes.length()
    if sound {
      Some(run)
    } else {
      None
    }
  } catch {
    _ => None
  }
}
