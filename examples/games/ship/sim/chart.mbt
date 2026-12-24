///|
#derive(Eq, Debug)
pub(all) enum PlaceKind {
  Sea(FoeKind)
  /// A tougher ship for a better reward.
  Bounty(FoeKind)
  Market
  Rescue
  Wreck
  Inlet
  Toll
}

///|
pub struct Place {
  kind : PlaceKind
  column : Int32
  row : Int32
  /// Rows of the next column that can be reached from here.
  next : Array[Int32]
}

///|
/// Sections to the harbor.
pub let columns : Int32 = 10

///|
/// Columns where something new is taught, all of them battles that cannot be
/// avoided, so nobody meets the flagship without having seen its parts.
pub let shield_column : Int32 = 1

///|
pub let crew_column : Int32 = 3

///|
pub let power_column : Int32 = 5

///|
pub let raid_column : Int32 = 7

///|
/// Lay out one voyage: battles and quiet places in turn, two or three ways
/// through, and never all of them from one place.
fn chart(rng : @random.Rng) -> Array[Array[Place]] {
  let first = [Market, Rescue, Wreck]
  let second = [Inlet, Market, Sea(rng.pick([Ironclad, Brander]))]
  let third = [Toll, Inlet, rng.pick([Rescue, Wreck])]
  for column in [first, second, third] {
    rng.shuffle(column)
  }
  fn fork(kind : FoeKind) -> Array[PlaceKind] {
    let pair = [Sea(kind), Bounty(kind)]
    rng.shuffle(pair)
    pair
  }

  let last = [Market, Inlet]
  rng.shuffle(last)
  let kinds : Array[Array[PlaceKind]] = [
    [Sea(Skiff)],
    [Sea(Ironclad)],
    first,
    fork(Brander),
    second,
    fork(Swift),
    third,
    fork(Hooker),
    last,
    [Sea(Flagship)],
  ]
  kinds.mapi((column, places) => {
    let ahead = if column + 1 < kinds.length() {
      kinds[column + 1].length()
    } else {
      0
    }
    places.mapi((row, kind) => {
      kind,
      column,
      row,
      next: ways(row, places.length(), ahead),
    })
  })
}

///|
fn ways(row : Int32, here : Int32, ahead : Int32) -> Array[Int32] {
  if ahead <= 1 || here == 1 || here == ahead {
    Array::makei(ahead, i => i)
  } else if here == 3 {
    [[0], [0, 1], [1]][row]
  } else {
    [[0, 1], [1, 2]][row]
  }
}
