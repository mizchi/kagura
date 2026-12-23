///|
pub let last_day : Int32 = 12

///|
/// Money that buys the valley.
pub let goal : Int32 = 4000

///|
/// Minutes after midnight when the day starts and ends.
pub let day_start : Int32 = 360

///|
pub let day_end : Int32 = 1200

///|
pub let max_stamina : Int32 = 100

///|
/// Stamina left the morning after being outside when the day ended.
pub let tired_stamina : Int32 = 70

///|
pub let walk_minutes : Int32 = 3

///|
#derive(Eq, Debug)
pub(all) enum Crop {
  Radish
  Turnip
  Potato
  Strawberry
  Pumpkin
}

///|
pub let crops : Array[Crop] = [Radish, Turnip, Potato, Strawberry, Pumpkin]

///|
pub(all) struct CropInfo {
  /// Price of one seed.
  seed : Int32
  /// Watered nights until it can be picked.
  nights : Int32
  /// Watered nights between later pickings; 0 when the plant is used up.
  again : Int32
  /// What one picking sells for.
  price : Int32
  /// First day the shop sells the seed.
  opens : Int32
}

///|
pub fn Crop::info(self : Crop) -> CropInfo {
  match self {
    Radish => { seed: 6, nights: 1, again: 0, price: 18, opens: 2, }
    Turnip => { seed: 14, nights: 2, again: 0, price: 44, opens: 2, }
    Potato => { seed: 28, nights: 3, again: 0, price: 88, opens: 2, }
    Strawberry => { seed: 70, nights: 3, again: 1, price: 40, opens: 5, }
    Pumpkin => { seed: 55, nights: 5, again: 0, price: 200, opens: 5, }
  }
}

///|
fn Crop::index(self : Crop) -> Int32 {
  crops.search(self).unwrap()
}

///|
/// Everything that can be in the basket.
#derive(Eq, Debug)
pub(all) enum Good {
  Produce(Crop)
  Egg
  Grass
  Crystal
  Gold
  Copper
}

///|
pub fn Good::price(self : Good) -> Int32 {
  match self {
    Produce(crop) => crop.info().price
    Egg => 40
    Grass => 8
    Crystal => 40
    Gold => 80
    Copper => 15
  }
}

///|
/// Where money comes from, for the books.
#derive(Eq, Debug)
pub(all) enum Trade {
  Fields
  Mine
  Hens
  Wild
}

///|
pub let trades : Array[Trade] = [Fields, Mine, Hens, Wild]

///|
fn Good::trade(self : Good) -> Trade {
  match self {
    Produce(_) => Fields
    Egg => Hens
    Grass => Wild
    Crystal | Gold | Copper => Mine
  }
}

///|
/// Things the shop sells besides seeds.
#derive(Eq, Debug)
pub(all) enum Ware {
  Sprinkler
  WateringCan
  Pickaxe
  Coop
  Hen
}

///|
pub let wares : Array[Ware] = [Sprinkler, WateringCan, Pickaxe, Coop, Hen]

///|
pub(all) struct WareInfo {
  cost : Int32
  copper : Int32
  opens : Int32
}

///|
pub fn Ware::info(self : Ware) -> WareInfo {
  match self {
    Sprinkler => { cost: 40, copper: 2, opens: 4, }
    WateringCan => { cost: 100, copper: 0, opens: 4, }
    Pickaxe => { cost: 120, copper: 2, opens: 4, }
    Coop => { cost: 120, copper: 0, opens: 6, }
    Hen => { cost: 60, copper: 0, opens: 6, }
  }
}

///|
pub let max_hens : Int32 = 4

///|
/// Day the mine is cleared. It always rains that day, so nobody has to choose
/// between watering and a first look.
pub let mine_opens : Int32 = 3

///|
pub let shop_opens : Int32 = 2

///|
pub let cave_floors : Int32 = 3

///|
/// What stamina was spent on, for the books.
#derive(Eq, Debug)
pub(all) enum Chore {
  Dig
  Watering
  Harvesting
  Mining
  Care
  Mowing
}

///|
pub let chores : Array[Chore] = [
  Dig,
  Watering,
  Harvesting,
  Mining,
  Care,
  Mowing,
]
