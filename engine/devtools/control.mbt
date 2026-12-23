///|
/// Simulation gate owned by the engine loop. A game needs no code of its own:
/// while paused the loop keeps drawing and stops calling `update`.
pub struct RunControl {
  mut paused : Bool
  mut pending_steps : Int32
  /// Updates executed since the session started.
  mut updates : Int32
}

///|
pub fn RunControl::new() -> RunControl {
  { paused: false, pending_steps: 0, updates: 0, }
}

///|
pub fn RunControl::pause(self : RunControl, value : Bool) -> Unit {
  self.paused = value
  self.pending_steps = 0
}

///|
/// Queue updates to run while paused, one per displayed frame. False when the
/// simulation is running or `count` is not positive.
pub fn RunControl::step(self : RunControl, count : Int32) -> Bool {
  if !self.paused || count <= 0 {
    return false
  }
  self.pending_steps += count
  true
}

///|
/// Called once per frame by the engine loop. False means "skip this update".
pub fn RunControl::begin_update(self : RunControl) -> Bool {
  if self.paused {
    if self.pending_steps <= 0 {
      return false
    }
    self.pending_steps -= 1
  }
  self.updates += 1
  true
}
