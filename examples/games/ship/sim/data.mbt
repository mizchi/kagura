///|
/// A room of either ship. Only ours has a workshop and a sickbay; only theirs
/// has a magazine.
#derive(Eq, Debug)
pub(all) enum Part {
  Guns
  Shield
  Engine
  Workshop
  Sickbay
  Magazine
}

///|
/// What leaves a gun.
#derive(Eq, Debug)
pub(all) enum Shell {
  Ball
  /// Sets the room on fire.
  Blaze
  /// Goes through the shield and breaks two pips.
  Pike
  /// Harmless, but strips two shield layers and stops them from returning.
  Wave
  /// Opens a leak.
  Borer
  /// Under the shield, three hull at once.
  Torpedo
  /// A boat with two raiders. The shield does not stop it.
  Boat
}

///|
/// Hull lost to one hit.
pub fn Shell::damage(self : Shell) -> Int32 {
  match self {
    Wave | Boat => 0
    Torpedo => 3
    _ => 1
  }
}

///|
/// Pips broken in the room by one hit.
pub fn Shell::wreck(self : Shell) -> Int32 {
  match self {
    Wave | Boat => 0
    Pike | Torpedo => 2
    _ => 1
  }
}

///|
pub fn Shell::ignores_shield(self : Shell) -> Bool {
  self is (Pike | Torpedo | Boat)
}

///|
/// Our guns.
#derive(Eq, Debug)
pub(all) enum GunKind {
  Light
  Twin
  Ripple
  Flamer
  Lance
}

///|
/// Times are in ticks of 1/60 s.
pub(all) struct GunStats {
  shell : Shell
  shots : Int32
  load : Int32
  /// Pips of power it needs.
  need : Int32
  price : Int32
}

///|
pub fn GunKind::stats(self : GunKind) -> GunStats {
  match self {
    Light => { shell: Ball, shots: 1, load: 300, need: 1, price: 26, }
    Twin => { shell: Ball, shots: 2, load: 480, need: 2, price: 44, }
    Ripple => { shell: Wave, shots: 1, load: 330, need: 1, price: 32, }
    Flamer => { shell: Blaze, shots: 1, load: 420, need: 1, price: 34, }
    Lance => { shell: Pike, shots: 1, load: 540, need: 1, price: 38, }
  }
}

///|
pub let gun_kinds : Array[GunKind] = [Light, Twin, Ripple, Flamer, Lance]

///|
pub let max_guns : Int32 = 4

///|
#derive(Eq, Debug)
pub(all) enum FoeKind {
  Skiff
  Ironclad
  Brander
  Swift
  Hooker
  Flagship
}

///|
/// One enemy gun: `count` shells every `period` ticks.
pub(all) struct FoeGunStats {
  shell : Shell
  count : Int32
  period : Int32
}

///|
pub(all) struct FoeStats {
  hull : Int32
  /// Shield layers while its shield room is whole. 0: it has no such room.
  shield : Int32
  /// Chance to dodge, in percent, while its engine room is whole.
  dodge : Int32
  guns : Array[FoeGunStats]
  coins : Int32
}

///|
fn foe_gun(shell : Shell, count : Int32, period : Int32) -> FoeGunStats {
  { shell, count, period, }
}

///|
/// Each ship asks for something else: aim, volleys, firefighting, the engine,
/// hands in one place, and at last all of them.
pub fn FoeKind::stats(self : FoeKind) -> FoeStats {
  match self {
    Skiff =>
      {
        hull: 8,
        shield: 0,
        dodge: 0,
        guns: [foe_gun(Ball, 1, 420)],
        coins: 14,
      }
    Ironclad =>
      {
        hull: 14,
        shield: 1,
        dodge: 0,
        guns: [foe_gun(Ball, 2, 540)],
        coins: 18,
      }
    Brander =>
      {
        hull: 26,
        shield: 1,
        dodge: 0,
        guns: [foe_gun(Blaze, 2, 600), foe_gun(Ball, 2, 520)],
        coins: 22,
      }
    Swift =>
      {
        hull: 32,
        shield: 2,
        dodge: 35,
        guns: [foe_gun(Borer, 2, 560), foe_gun(Ball, 3, 620)],
        coins: 24,
      }
    Hooker =>
      {
        hull: 48,
        shield: 2,
        dodge: 0,
        guns: [foe_gun(Boat, 1, 720), foe_gun(Ball, 4, 560)],
        coins: 28,
      }
    Flagship =>
      {
        hull: 92,
        shield: 3,
        dodge: 15,
        guns: [
          foe_gun(Ball, 5, 640),
          foe_gun(Blaze, 2, 700),
          foe_gun(Torpedo, 1, 960),
        ],
        coins: 0,
      }
  }
}

///|
/// Who works on our ship. Everyone can do everything.
#derive(Eq, Debug)
pub(all) enum Role {
  /// Loads guns faster than the others.
  Gunner
  /// Repairs, douses and patches faster.
  Fitter
  /// Beats raiders faster.
  Deckhand
  Guest
}

///|
/// What cost us hull, for the review at the end.
#derive(Eq, Debug)
pub(all) enum Cause {
  Shells
  Fires
  Leaks
  Torpedoes
  Raids
  Mishaps
}

///|
pub let causes : Array[Cause] = [
  Shells,
  Fires,
  Leaks,
  Torpedoes,
  Raids,
  Mishaps,
]

///|
/// Count hull lost to a cause in a list that has the order of `causes`.
fn blame(taken : Array[Int32], cause : Cause, amount : Int32) -> Unit {
  taken[causes.search(cause).unwrap()] += amount
}

///|
/// Ticks a shell is on its way.
pub fn Shell::flight(self : Shell) -> Int32 {
  match self {
    Torpedo => 80
    Boat => 110
    _ => flight
  }
}

///|
/// Every shell a shield can meet flies equally long, so they arrive in the order
/// they left.
let flight : Int32 = 44

///|
/// Ticks between shells of one volley.
let stagger : Int32 = 8

///|
/// The enemy shows which room it aims at this long before firing.
pub let aim_warning : Int32 = 240

///|
/// Ticks to walk from one room to the next.
pub let walk_ticks : Int32 = 45

///|
/// Water above this stops the room.
pub let flooded : Double = 50.0
