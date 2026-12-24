///|
/// The player is always Blue; which side moves first is chosen per map.
#derive(Eq, Debug)
pub(all) enum Side {
  Blue
  Red
}

///|
pub fn Side::other(self : Side) -> Side {
  match self {
    Blue => Red
    Red => Blue
  }
}

///|
fn Side::index(self : Side) -> Int32 {
  match self {
    Blue => 0
    Red => 1
  }
}

///|
fn Side::name(self : Side) -> String {
  match self {
    Blue => "blue"
    Red => "red"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum UnitKind {
  Infantry
  Rocketeer
  Tank
  Cannon
}

///|
/// Name used in snapshots and spot ids.
pub fn UnitKind::name(self : UnitKind) -> String {
  match self {
    Infantry => "infantry"
    Rocketeer => "rocketeer"
    Tank => "tank"
    Cannon => "cannon"
  }
}

///|
pub let unit_kinds : Array[UnitKind] = [Infantry, Rocketeer, Tank, Cannon]

///|
pub(all) struct UnitStats {
  cost : Int32
  /// Steps of plain ground per turn.
  pace : Int32
  /// Distances it can strike from, both included.
  near : Int32
  far : Int32
  /// On foot: may capture, crosses mountains, and forests do not slow it.
  foot : Bool
}

///|
/// Whether something this many cells away can be struck.
fn UnitStats::strikes(self : UnitStats, gap : Int32) -> Bool {
  gap >= self.near && gap <= self.far
}

///|
pub fn UnitKind::stats(self : UnitKind) -> UnitStats {
  match self {
    Infantry => { cost: 100, pace: 3, near: 1, far: 1, foot: true, }
    Rocketeer => { cost: 200, pace: 3, near: 1, far: 1, foot: true, }
    Tank => { cost: 400, pace: 5, near: 1, far: 1, foot: false, }
    Cannon => { cost: 400, pace: 4, near: 2, far: 3, foot: false, }
  }
}

///|
/// Damage a full-strength unit does on open ground, out of `full_hp`.
fn UnitKind::power(self : UnitKind, target : UnitKind) -> Int32 {
  match (self, target) {
    (Infantry, Infantry) => 6
    (Infantry, Rocketeer) => 7
    (Infantry, Tank) => 1
    (Infantry, Cannon) => 5
    (Rocketeer, Infantry) => 3
    (Rocketeer, Rocketeer) => 5
    (Rocketeer, Tank) => 8
    (Rocketeer, Cannon) => 8
    (Tank, Infantry) => 8
    (Tank, Rocketeer) => 6
    (Tank, Tank) => 6
    (Tank, Cannon) => 10
    (Cannon, Infantry) => 7
    (Cannon, Rocketeer) => 7
    (Cannon, Tank) => 8
    (Cannon, Cannon) => 8
  }
}

///|
pub let full_hp : Int32 = 10

///|
/// Work left on an untouched building. A capture takes off the unit's strength,
/// so a healthy one needs two turns and a wounded one more.
pub let full_claim : Int32 = 20

///|
/// Gold per house at the start of its owner's turn.
pub let income : Int32 = 100

///|
/// Strength regained at the start of a turn on an own building.
pub let repair : Int32 = 2

///|
#derive(Eq, Debug)
pub(all) enum Terrain {
  Plain
  Forest
  Mountain
  River
  Bridge
  House
  Factory
  Base
}

///|
pub fn Terrain::building(self : Terrain) -> Bool {
  self is (House | Factory | Base)
}

///|
/// Taken off every hit on a unit standing here.
pub fn Terrain::cover(self : Terrain) -> Int32 {
  match self {
    Forest | House | Factory => 1
    Mountain | Base => 2
    Plain | River | Bridge => 0
  }
}

///|
/// Steps spent entering, or None where the unit cannot go.
pub fn Terrain::steps(self : Terrain, foot : Bool) -> Int32? {
  match self {
    Plain | Bridge | House | Factory | Base => Some(1)
    Forest => Some(if foot { 1 } else { 2 })
    Mountain => if foot { Some(2) } else { None }
    River => None
  }
}

///|
/// Damage of one strike: strength scales it and cover subtracts from it, down
/// to nothing. No luck, so a forecast is a promise.
pub fn strike(
  from : UnitKind,
  hp : Int32,
  target : UnitKind,
  cover : Int32,
) -> Int32 {
  ((from.power(target) * hp * 2 + full_hp) / (full_hp * 2) - cover).max(0)
}
