///|
priv struct Trail[T] {
  item : T
  mut age : Int32
}

///|
/// Things that stay on screen for a few steps after they happened, such as the
/// line of a shot. The game says what they are and draws them.
struct Trails[T] {
  life : Int32
  items : Array[Trail[T]]
}

///|
/// `life` is how many steps each one lasts.
pub fn[T] Trails::new(life : Int32) -> Trails[T] {
  { life, items: [], }
}

///|
pub fn[T] Trails::add(self : Trails[T], item : T) -> Unit {
  self.items.push({ item, age: 0, })
}

///|
pub fn[T] Trails::step(self : Trails[T]) -> Unit {
  for trail in self.items {
    trail.age += 1
  }
  self.items.retain(trail => trail.age < self.life)
}

///|
pub fn[T] Trails::clear(self : Trails[T]) -> Unit {
  self.items.clear()
}

///|
/// Visit them, oldest first, with their age: 0.0 when new, up to 1.0.
pub fn[T] Trails::each(self : Trails[T], draw : (T, Double) -> Unit) -> Unit {
  for trail in self.items {
    draw(trail.item, trail.age.to_double() / self.life.to_double())
  }
}
