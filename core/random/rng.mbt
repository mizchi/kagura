///|
/// Seeded random numbers for game rules. The same seed gives the same numbers
/// on every target, so a run can be replayed from its seed and its inputs.
///
/// A 32-bit xorshift: small and fast, not for secrets.
#derive(Debug)
struct Rng {
  mut state : UInt32
}

///|
pub fn Rng::new(seed : Int32) -> Rng {
  let rng = { state: seed.reinterpret_as_uint() * 2654435761U + 0x9e3779b9U, }
  // Zero is the one state xorshift never leaves.
  if rng.state == 0U {
    rng.state = 1U
  }
  // Seeds next to each other start alike; a few steps pull them apart.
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
/// 0 to `limit - 1`. With nothing to choose from (`limit` of 0 or less) it is 0
/// and no number is used up.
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
/// 0.0 up to but not including 1.0, in steps of 2^-24.
pub fn Rng::unit(self : Rng) -> Double {
  self.below(1 << 24).to_double() / (1 << 24).to_double()
}

///|
/// `low` up to but not including `high`.
pub fn Rng::between(self : Rng, low : Double, high : Double) -> Double {
  low + (high - low) * self.below(1 << 24).to_double() / (1 << 24).to_double()
}

///|
/// True with this probability, 0.0 to 1.0.
pub fn Rng::chance(self : Rng, probability : Double) -> Bool {
  self.unit() < probability
}

///|
/// True this many times out of a hundred. A number is used up even at 0 and
/// 100, so changing a percentage does not shift the numbers after it.
pub fn Rng::percent(self : Rng, percent : Int32) -> Bool {
  self.below(100) < percent
}

///|
/// One element. `items` must not be empty.
pub fn[T] Rng::pick(self : Rng, items : Array[T]) -> T {
  items[self.below(items.length())]
}

///|
/// An index, each as likely as its weight. Weights are 0 or more, and at least
/// one is positive.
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
