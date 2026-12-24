///|
/// Seeded random numbers. The same seed gives the same run on every target, so
/// a test can replay what a player saw.
struct Rng {
  mut state : UInt32
}

///|
pub fn Rng::new(seed : Int32) -> Rng {
  let rng = { state: seed.reinterpret_as_uint() * 2654435761U + 0x9e3779b9U, }
  if rng.state == 0U {
    rng.state = 1U
  }
  for _ in 0..<4 {
    rng.next() |> ignore
  }
  rng
}

///|
fn Rng::next(self : Rng) -> UInt32 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  x
}

///|
/// 0 to `limit - 1`; 0 when `limit` is 0 or less.
pub fn Rng::below(self : Rng, limit : Int32) -> Int32 {
  if limit <= 0 {
    return 0
  }
  ((self.next() >> 4) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// `low` to `high`, both included.
pub fn Rng::range(self : Rng, low : Int32, high : Int32) -> Int32 {
  low + self.below(high - low + 1)
}

///|
/// 0.0 up to but not including 1.0.
pub fn Rng::unit(self : Rng) -> Double {
  self.below(1 << 24).to_double() / (1 << 24).to_double()
}

///|
pub fn Rng::chance(self : Rng, probability : Double) -> Bool {
  self.unit() < probability
}

///|
/// One element. `items` must not be empty.
pub fn[T] Rng::pick(self : Rng, items : Array[T]) -> T {
  items[self.below(items.length())]
}

///|
/// Index drawn in proportion to its weight.
pub fn Rng::weighted(self : Rng, weights : Array[Int32]) -> Int32 {
  let mut roll = self.below(weights.fold(init=0, (sum, w) => sum + w))
  for index, weight in weights {
    if roll < weight {
      return index
    }
    roll -= weight
  }
  weights.length() - 1
}

///|
/// Fisher-Yates, in place.
pub fn[T] Rng::shuffle(self : Rng, items : Array[T]) -> Unit {
  for i = items.length() - 1; i > 0; i = i - 1 {
    let j = self.below(i + 1)
    let held = items[i]
    items[i] = items[j]
    items[j] = held
  }
}
