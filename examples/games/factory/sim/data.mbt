///|
#derive(Eq, Debug)
pub(all) enum Item {
  IronOre
  CopperOre
  Coal
  IronPlate
  CopperPlate
  Gear
  Motor
  Clock
}

///|
pub let items : Array[Item] = [
  IronOre,
  CopperOre,
  Coal,
  IronPlate,
  CopperPlate,
  Gear,
  Motor,
  Clock,
]

///|
/// Slot of this item in a machine's stock.
pub fn Item::index(self : Item) -> Int32 {
  match self {
    IronOre => 0
    CopperOre => 1
    Coal => 2
    IronPlate => 3
    CopperPlate => 4
    Gear => 5
    Motor => 6
    Clock => 7
  }
}

///|
pub fn Item::name(self : Item) -> String {
  match self {
    IronOre => "鉄鉱石"
    CopperOre => "銅鉱石"
    Coal => "石炭"
    IronPlate => "鉄板"
    CopperPlate => "銅板"
    Gear => "歯車"
    Motor => "モーター"
    Clock => "時計"
  }
}

///|
/// Paid for every one that reaches the depot, ordered or not. Anything the
/// factory can make sells, so money never runs dry.
pub fn Item::price(self : Item) -> Int32 {
  match self {
    IronOre | CopperOre | Coal => 1
    IronPlate | CopperPlate => 2
    Gear => 3
    Motor => 5
    Clock => 10
  }
}

///|
#derive(Eq, Debug)
pub(all) enum Kind {
  Miner
  Furnace
  Assembler
  Generator
}

///|
pub let kinds : Array[Kind] = [Miner, Furnace, Assembler, Generator]

///|
pub fn Kind::name(self : Kind) -> String {
  match self {
    Miner => "採掘機"
    Furnace => "炉"
    Assembler => "組立機"
    Generator => "発電機"
  }
}

///|
pub fn Kind::cost(self : Kind) -> Int32 {
  match self {
    Miner => 25
    Furnace => 30
    Assembler => 50
    Generator => 60
  }
}

///|
/// The order that brings it. The miner comes a little later than its order:
/// after the first delivery.
pub fn Kind::unlocked_at(self : Kind) -> Int32 {
  match self {
    Miner => 0
    Furnace => 1
    Assembler => 2
    Generator => 3
  }
}

///|
/// Price of one belt cell, whatever its shape.
pub let belt_cost : Int32 = 1

///|
/// Price of making one machine electric.
pub let electric_cost : Int32 = 25

///|
/// What it takes to make one item.
pub(all) struct Recipe {
  kind : Kind
  /// One of each.
  inputs : Array[Item]
  /// Items per minute at normal speed.
  pace : Int32
  /// Only an electric machine can make it.
  electric : Bool
}

///|
/// The furnace is slower than the miner and the gear bench slower than the
/// furnace, so the slowest place moves along the line as each one is fixed.
pub fn Item::recipe(self : Item) -> Recipe {
  match self {
    IronOre | CopperOre | Coal =>
      { kind: Miner, inputs: [], pace: 30, electric: false, }
    IronPlate =>
      { kind: Furnace, inputs: [IronOre], pace: 20, electric: false, }
    CopperPlate =>
      { kind: Furnace, inputs: [CopperOre], pace: 20, electric: false, }
    Gear =>
      {
        kind: Assembler,
        inputs: [IronPlate, CopperPlate],
        pace: 15,
        electric: false,
      }
    Motor =>
      { kind: Assembler, inputs: [Gear, CopperPlate], pace: 8, electric: true, }
    Clock =>
      { kind: Assembler, inputs: [Motor, Gear], pace: 8, electric: true, }
  }
}

///|
/// What an assembler can be set to.
pub let assembled : Array[Item] = [Gear, Motor, Clock]

///|
/// How much faster a fully powered electric machine is.
pub let electric_boost : Double = 2.0

///|
/// Speed left to an ordinary machine when an electric one loses all power. It
/// keeps coal miners digging, so a blackout can always be recovered from.
pub let hand_speed : Double = 0.5

///|
pub let electric_draw : Int32 = 4

///|
pub let generator_output : Int32 = 12

///|
/// Coal one generator burns per minute.
pub let coal_pace : Int32 = 12

///|
pub(all) struct Order {
  item : Item
  count : Int32
  /// Seconds until the deadline.
  seconds : Int32
  reward : Int32
}

///|
/// Each order asks for one more link of the chain: carry, smelt, combine, power,
/// then all of them.
pub let orders : Array[Order] = [
  { item: IronOre, count: 20, seconds: 180, reward: 30, },
  { item: IronPlate, count: 50, seconds: 240, reward: 40, },
  { item: Gear, count: 50, seconds: 270, reward: 60, },
  { item: Motor, count: 36, seconds: 270, reward: 80, },
  { item: Clock, count: 36, seconds: 270, reward: 100, },
]

///|
pub let start_money : Int32 = 50

///|
pub let start_trust : Int32 = 3

///|
/// Seconds granted when a deadline is missed, for one point of trust.
pub let extension : Int32 = 60
