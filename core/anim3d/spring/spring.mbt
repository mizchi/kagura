///|
/// One-dimensional spring. Velocity is displacement per fixed simulation tick.
pub struct Spring {
  value : Double
  velocity : Double
}

///|
pub fn Spring::new(value : Double) -> Spring {
  { value, velocity: 0, }
}

///|
/// Integrate one tick with per-tick stiffness and retained velocity.
/// Bounds clip both the displacement and the velocity carried to the next step.
pub fn Spring::step(
  self : Spring,
  target : Double,
  stiffness~ : Double,
  retention~ : Double,
  min? : Double,
  max? : Double,
) -> Spring {
  let v = self.velocity * retention + (target - self.value) * stiffness
  let mut value = self.value + v
  if min is Some(low) {
    value = value.max(low)
  }
  if max is Some(high) {
    value = value.min(high)
  }
  { value, velocity: value - self.value, }
}
