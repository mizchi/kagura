///|
/// A hold measured in fixed updates. Update input and presentation first,
/// then skip the simulation for each tick consumed by the hold.
pub struct Hitstop {
  mut remaining : Int32
}

///|
pub fn Hitstop::new() -> Hitstop {
  { remaining: 0, }
}

///|
/// Keep the longest outstanding duration by default. Use replace when
/// superseding a previous reaction, even when the new hold is shorter.
pub fn Hitstop::request(
  self : Hitstop,
  ticks : Int32,
  replace~ : Bool = false,
) -> Unit {
  self.remaining = if replace {
    ticks.max(0)
  } else {
    self.remaining.max(ticks)
  }
}

///|
pub fn Hitstop::cancel(self : Hitstop) -> Unit {
  self.remaining = 0
}

///|
/// True also on the last frozen tick. The next tick resumes normally.
pub fn Hitstop::consume_tick(self : Hitstop) -> Bool {
  if self.remaining == 0 {
    return false
  }
  self.remaining -= 1
  true
}
