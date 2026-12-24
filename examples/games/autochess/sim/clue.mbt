///|
/// Something visible in a finished battle that the player can change next time.
#derive(Eq, Debug)
pub(all) enum Clue {
  Nobody
  /// Slots left empty.
  OpenSlots(Int32)
  /// A back-row unit fell first, to an enemy that jumped over the front.
  BackCut(Kind)
  /// One blast of fire caught this many.
  Burned(Int32)
  /// One shot along a row caught this many.
  Raked(Int32)
  /// Seconds until the first of the front fell.
  FrontFell(Kind, Int32)
  OrderUnused
  TimedOut
  /// Percent of the enemy's hit points still standing.
  Close(Int32)
  /// Gold held while losing.
  Savings(Int32)
  Outmatched
}

///|
/// Why a lost battle was lost, most useful first, two at most.
pub fn Campaign::clues(self : Campaign) -> Array[Clue] {
  guard self.battle is Some(battle) else { return [] }
  let ours = battle.fighters.filter(fighter => fighter.side == Ours)
  if ours.length() == 0 {
    return [Nobody]
  }
  let clues : Array[Clue] = []
  let taken = ours.fold(init=0, (sum, fighter) => sum + fighter.taken).max(1)
  // Share of our wounds that one kind of enemy caused, in percent.
  let share = (kind : Kind) => {
    battle.fighters.fold(init=0, (sum, fighter) => {
      if fighter.side == Theirs && fighter.kind == kind {
        sum + fighter.dealt
      } else {
        sum
      }
    }) *
    100 /
    taken
  }
  let fallen = ours.filter(fighter => fighter.fell_at >= 0)
  let first = least(fallen, fighter => fighter.fell_at)
  if first is Some(first) &&
    first.kind.is_ranged() &&
    first.slain_by == Some(Shadow) {
    clues.push(BackCut(first.kind))
  }
  let caught = (kind : Kind) => battle.widest.get(kind).unwrap_or(0)
  if caught(Flame) >= 2 && share(Flame) >= 20 {
    clues.push(Burned(caught(Flame)))
  }
  if caught(Cannon) >= 2 && share(Cannon) >= 20 {
    clues.push(Raked(caught(Cannon)))
  }
  let open = self.slots - ours.length()
  if open > 0 && self.units.length() > ours.length() {
    clues.push(OpenSlots(open))
  }
  if first is Some(first) && !first.kind.is_ranged() && first.fell_at < 9 * 60 {
    clues.push(FrontFell(first.kind, first.fell_at / 60))
  }
  if self.open(Orders) && battle.order is None {
    clues.push(OrderUnused)
  }
  if battle.timed_out {
    clues.push(TimedOut)
  }
  let whole = battle.fighters.fold(init=0, (sum, fighter) => {
    if fighter.side == Theirs {
      sum + fighter.max_hp
    } else {
      sum
    }
  })
  let left = battle.strength(Theirs) * 100 / whole
  if left <= 25 {
    clues.push(Close(left.max(1)))
  }
  if self.gold >= interest_step {
    clues.push(Savings(self.gold))
  }
  if clues.length() == 0 {
    clues.push(Outmatched)
  }
  clues.iter().take(2).to_array()
}
