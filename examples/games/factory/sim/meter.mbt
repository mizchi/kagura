///|
/// Amount per minute over the last few seconds, one slot per second.
struct Meter {
  slots : Array[Double]
  mut at : Int32
  mut filled : Int32
}

///|
fn Meter::new(seconds : Int32) -> Meter {
  { slots: Array::make(seconds, 0.0), at: 0, filled: 0, }
}

///|
fn Meter::add(self : Meter, amount : Double) -> Unit {
  self.slots[self.at] += amount
}

///|
/// Close the current second.
fn Meter::roll(self : Meter) -> Unit {
  let count = self.slots.length()
  self.at = (self.at + 1) % count
  self.slots[self.at] = 0.0
  self.filled = (self.filled + 1).min(count - 1)
}

///|
fn Meter::reset(self : Meter) -> Unit {
  self.slots.fill(0.0)
  self.filled = 0
}

///|
/// The open second is left out, so the value does not dip at its start.
fn Meter::per_minute(self : Meter) -> Double {
  if self.filled == 0 {
    return 0.0
  }
  let mut sum = 0.0
  for i, amount in self.slots {
    if i != self.at {
      sum += amount
    }
  }
  sum / self.filled.to_double() * 60.0
}
