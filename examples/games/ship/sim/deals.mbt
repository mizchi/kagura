///|
/// Something gained, or lost when negative.
#derive(Eq, Debug)
pub(all) enum Gain {
  Coins(Int32)
  Hull(Int32)
  Weapon(GunKind)
  /// One more pair of hands.
  Hand
  Reactor
  Level(Part)
  Fight(FoeKind)
}

///|
pub(all) struct Chance {
  percent : Int32
  gains : Array[Gain]
}

///|
/// One choice on a page. The price and every possible result are data, so the
/// screen shows exactly what will happen.
pub(all) struct Deal {
  label : String
  price : Int32
  chances : Array[Chance]
}

///|
fn deal(label : String, gains : Array[Gain], price~ : Int32 = 0) -> Deal {
  { label, price, chances: [{ percent: 100, gains, }], }
}

///|
fn gamble(
  label : String,
  percent : Int32,
  good : Array[Gain],
  bad : Array[Gain],
) -> Deal {
  {
    label,
    price: 0,
    chances: [
      { percent, gains: good, },
      { percent: 100 - percent, gains: bad, },
    ],
  }
}

///|
#derive(Eq, Debug)
pub(all) enum PageKind {
  /// Spoils of a won battle.
  Spoils
  Visit(PlaceKind)
}

///|
pub struct Page {
  kind : PageKind
  deals : Array[Deal]
}

///|
/// A gun we do not carry yet, or any gun when we have them all.
fn Voyage::new_gun(self : Voyage) -> GunKind {
  let missing = gun_kinds.filter(kind => {
    !self.ship.guns.iter().any(gun => gun.kind == kind)
  })
  self.rng.pick(if missing.length() > 0 { missing } else { gun_kinds })
}

///|
fn Voyage::room_for_gun(self : Voyage) -> Bool {
  self.ship.guns.length() < max_guns
}

///|
/// Whether the player hands out power. Before that it goes to the rooms by
/// itself, and a bigger room would do nothing they could see.
pub fn Voyage::shares_power(self : Voyage) -> Bool {
  self.column >= power_column
}

///|
fn Voyage::spoils(self : Voyage, battle : Battle) -> Page {
  let rich = battle.foe.bounty
  let coins = deal("金目の物を集める", [
    Coins(if rich { 22 } else { 13 }),
  ])
  let deals = if self.column == 0 {
    // The second gun makes the volley possible, so it is not optional.
    [deal("敵の船から大砲を外して積む", [Weapon(Twin)])]
  } else if self.column == shield_column {
    // The first special gun is a choice between two.
    let guns = [Ripple, Flamer, Lance]
    self.rng.shuffle(guns)
    [
      deal("船首の大砲を外して積む", [Weapon(guns[0])]),
      deal("船尾の大砲を外して積む", [Weapon(guns[1])]),
      coins,
    ]
  } else {
    [
      coins,
      deal("板と釘を外して、船体を直す", [
        Hull(if rich { 8 } else { 6 }),
      ]),
      if rich && self.room_for_gun() {
        deal("敵の船から大砲を外して積む", [Weapon(self.new_gun())])
      } else if rich || !self.shares_power() {
        deal("敵の船から石炭と炉の部品を運ぶ", [Reactor])
      } else {
        deal("部屋を広げる部品を外す", [
          Level(self.rng.pick(self.upgradable())),
        ])
      },
    ]
  }
  { kind: Spoils, deals, }
}

///|
fn Voyage::visit(self : Voyage, place : PlaceKind) -> Page {
  let deals = match place {
    Rescue =>
      [
        deal("小舟を出して助ける", [
          Hull(-3),
          if self.ship.crew.length() < 4 {
            Hand
          } else {
            Coins(20)
          },
        ]),
        gamble("綱をかけて引っぱる", 70, [Coins(16)], [Hull(-4)]),
        deal("水と食べ物だけ渡して進む", []),
      ]
    Wreck =>
      [
        deal("浮いている荷物だけ拾う", [Coins(9)]),
        gamble(
          "沈みかけた船の中まで探す",
          60,
          if self.room_for_gun() {
            [Weapon(self.new_gun())]
          } else {
            [Coins(28)]
          },
          [Hull(-4)],
        ),
      ]
    Inlet => {
      let deals = [
        deal("いかりを下ろして、船体を直す", [Hull(9)]),
        deal("炉を手入れする", [Reactor]),
      ]
      if self.shares_power() {
        deals.push(
          deal("部屋を広げる", [Level(self.rng.pick(self.upgradable()))]),
        )
      }
      deals
    }
    Toll =>
      [
        deal("通行料を払う", [], price=14),
        gamble("夜を待って、すり抜ける", 55, [], [Hull(-5)]),
        deal("押し通る", [Fight(Ironclad)]),
      ]
    _ => []
  }
  { kind: Visit(place), deals, }
}

///|
/// Rooms that can still grow. Gun pips follow the guns.
pub fn Voyage::upgradable(self : Voyage) -> Array[Part] {
  let parts = [Shield, Engine, Workshop].filter(part => {
    self.ship.room(part).level < max_level(part)
  })
  if parts.length() == 0 {
    [Engine]
  } else {
    parts
  }
}

///|
pub fn max_level(part : Part) -> Int32 {
  match part {
    Shield => 4
    Engine => 4
    _ => 3
  }
}

///|
/// Things a market sells.
#derive(Eq, Debug)
pub(all) enum Ware {
  Planks
  Boiler
  Extend(Part)
  Cannon(GunKind)
}

///|
/// Hull one purchase of planks mends.
pub let planks : Int32 = 4

///|
/// Power beyond this, apart from the guns' own, would find no room.
let max_boiler : Int32 = 11

///|
pub fn Ware::price(self : Ware) -> Int32 {
  match self {
    Planks => 7
    Boiler => 28
    Extend(Shield) => 20
    Extend(_) => 14
    Cannon(kind) => kind.stats().price
  }
}

///|
/// Why this cannot be bought, or "" when it can.
pub fn Voyage::buy_problem(self : Voyage, ware : Ware) -> String {
  let ship = self.ship
  let full = match ware {
    Planks if ship.hull >= ship.max_hull => "船体は傷んでいません。"
    Boiler if ship.reactor - ship.gun_need() >= max_boiler =>
      "炉はもう大きくできません。"
    Extend(part) if ship.room(part).level >= max_level(part) =>
      "この部屋はもう広げられません。"
    Cannon(_) if !self.room_for_gun() =>
      "大砲は\{max_guns}門までです。先に1門売ると積めます。"
    _ => ""
  }
  if full != "" {
    full
  } else if self.coins < ware.price() {
    "金貨が \{ware.price() - self.coins} 枚足りません。"
  } else {
    ""
  }
}

///|
pub fn Voyage::buy(self : Voyage, ware : Ware) -> Bool {
  if self.buy_problem(ware) != "" {
    return false
  }
  self.coins -= ware.price()
  match ware {
    Planks => self.gain(Hull(planks))
    Boiler => self.gain(Reactor)
    Extend(part) => self.gain(Level(part))
    Cannon(kind) => {
      self.gain(Weapon(kind))
      self.wares.retain(other => other != ware)
    }
  }
  true
}

///|
pub fn GunKind::resale(self : GunKind) -> Int32 {
  self.stats().price / 2
}

///|
/// Why this gun cannot be sold, or "" when it can. One gun that can sink a ship
/// always stays on board.
pub fn Voyage::sell_problem(self : Voyage, index : Int32) -> String {
  let others = self.ship.guns.iter().map(gun => gun.kind).to_array()
  others.remove(index) |> ignore
  if others.iter().any(kind => kind.stats().shell.damage() > 0) {
    ""
  } else {
    "船体に当たる大砲が、ほかにありません。"
  }
}

///|
pub fn Voyage::sell(self : Voyage, index : Int32) -> Bool {
  let ship = self.ship
  if self.sell_problem(index) != "" {
    return false
  }
  self.coins += ship.remove_gun(index).kind.resale()
  true
}

///|
fn Voyage::gain(self : Voyage, gain : Gain) -> Unit {
  let ship = self.ship
  match gain {
    Coins(n) => self.coins += n
    // An accident never sinks the ship: that is decided in battle.
    Hull(n) => {
      let before = ship.hull
      ship.hull = (ship.hull + n).min(ship.max_hull).max(1)
      if n < 0 {
        self.taken[causes.search(Mishaps).unwrap()] += before - ship.hull
      }
    }
    Weapon(kind) => ship.add_gun(kind) |> ignore
    Hand => ship.crew.push(Sailor::new(Guest, Workshop))
    Reactor => {
      ship.reactor += 1
      ship.share_power()
    }
    Level(part) => {
      let room = ship.room(part)
      room.level = (room.level + 1).min(max_level(part))
      ship.share_power()
    }
    Fight(kind) => self.start_battle(kind, bounty=false)
  }
}
