///|
/// Whether a d20 is rolled once, or twice keeping the better or the worse.
#derive(Eq, Debug)
pub(all) enum Edge {
  Flat
  Advantage
  Disadvantage
}

///|
/// Several reasons on both sides cancel out, as at the table.
pub fn Edge::of(better : Bool, worse : Bool) -> Edge {
  if better == worse {
    Flat
  } else if better {
    Advantage
  } else {
    Disadvantage
  }
}

///|
/// One d20 against a number to reach.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Roll {
  /// The die that counts, 1 to 20.
  die : Int32
  /// The die that was set aside, or 0.
  spare : Int32
  bonus : Int32
  against : Int32
  success : Bool
  critical : Bool
}

///|
pub fn Roll::total(self : Roll) -> Int32 {
  self.die + self.bonus
}

///|
/// Roll a d20. 1 always fails, and `critical_from` or more always succeeds.
/// A die at or below `lucky` is rolled once more.
pub fn roll_d20(
  rng : @random.Rng,
  bonus : Int32,
  against : Int32,
  edge~ : Edge = Flat,
  critical_from~ : Int32 = 20,
  lucky~ : Int32 = 0,
) -> Roll {
  let first = rng.range(1, 20)
  let second = if edge == Flat { 0 } else { rng.range(1, 20) }
  let (die, spare) = match edge {
    Flat => (first, 0)
    Advantage => (first.max(second), first.min(second))
    Disadvantage => (first.min(second), first.max(second))
  }
  let die = if die <= lucky { rng.range(1, 20) } else { die }
  judge(die, spare, bonus, against, critical_from)
}

///|
fn judge(
  die : Int32,
  spare : Int32,
  bonus : Int32,
  against : Int32,
  critical_from : Int32,
) -> Roll {
  let critical = die >= critical_from
  {
    die,
    spare,
    bonus,
    against,
    success: critical || (die > 1 && die + bonus >= against),
    critical,
  }
}

///|
/// Dice such as 2d8+3.
#derive(Eq, Debug)
pub(all) struct Dice {
  count : Int32
  sides : Int32
  bonus : Int32
}

///|
pub fn d(count : Int32, sides : Int32, bonus~ : Int32 = 0) -> Dice {
  { count, sides, bonus, }
}

///|
/// Roll them; `times` multiplies how many dice are thrown, not the bonus.
pub fn Dice::roll(self : Dice, rng : @random.Rng, times~ : Int32 = 1) -> Int32 {
  let mut sum = self.bonus
  for _ in 0..<(self.count * times) {
    sum += rng.range(1, self.sides)
  }
  sum
}

///|
/// Twice the average, so it stays a whole number.
pub fn Dice::doubled_average(self : Dice) -> Int32 {
  self.count * (self.sides + 1) + self.bonus * 2
}

///|
pub fn Dice::text(self : Dice) -> String {
  if self.bonus > 0 {
    "\{self.count}d\{self.sides}+\{self.bonus}"
  } else {
    "\{self.count}d\{self.sides}"
  }
}
